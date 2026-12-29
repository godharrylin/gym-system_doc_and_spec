-- Phase 05 方案 B，正式上線前在目標業務資料庫單獨執行。
-- 先確認 DB_NAME()、維護時段與空間。預設只預覽，核准後明確改為 0 才補建。
-- 逐支自動提交，失敗後修正原因再重跑。保留現有 PK、UQ 及所有索引。
-- 索引提供 Seek 路徑，執行計畫於 Phase 09 在本機或測試環境確認。
SET NOCOUNT ON;
DECLARE @PreviewOnly bit = 1;

IF @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) <> 0
    THROW 51000, N'請使用無外層交易且關閉 IMPLICIT_TRANSACTIONS 的連線。', 1;

-- 首鍵相符的複合索引無法保證單欄唯一性。INCLUDE 不計入鍵數。
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes i
    JOIN sys.index_columns k ON k.object_id=i.object_id AND k.index_id=i.index_id
    WHERE i.object_id=OBJECT_ID(N'dbo.sdt_profile', N'U')
      AND i.is_primary_key=1 AND i.type=1 AND i.is_disabled=0
      AND i.is_hypothetical=0 AND i.has_filter=0 AND k.key_ordinal>0
    GROUP BY i.index_id
    HAVING COUNT(*)=1 AND MAX(COL_NAME(k.object_id,k.column_id))=N'usr_id'
)
    THROW 51002, N'需要有效的 dbo.sdt_profile(usr_id) 單欄叢集主鍵。', 1;

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes i
    JOIN sys.index_columns k ON k.object_id=i.object_id AND k.index_id=i.index_id
    WHERE i.object_id=OBJECT_ID(N'dbo.orders', N'U')
      AND i.is_unique=1 AND i.type IN (1,2) AND i.is_disabled=0
      AND i.is_hypothetical=0 AND i.has_filter=0 AND k.key_ordinal>0
    GROUP BY i.index_id
    HAVING COUNT(*)=1 AND MAX(COL_NAME(k.object_id,k.column_id))=N'orders_id'
)
    THROW 51003, N'需要有效的 dbo.orders(orders_id) 單欄唯一約束或唯一索引。', 1;

DECLARE @Targets TABLE
(
    Seq int PRIMARY KEY,
    TableName sysname NOT NULL,
    KeyName sysname NOT NULL,
    ProposedName sysname NOT NULL,
    ExistingName sysname NULL,
    Result varchar(12) NULL
);

INSERT @Targets (Seq, TableName, KeyName, ProposedName) VALUES
    (1, N'sdt_profile',     N'usr_id',         N'IX_sdt_profile_usr_id'),
    (2, N'orders',          N'orders_id',      N'IX_orders_orders_id'),
    (3, N'order_items',     N'orders_sn',      N'IX_order_items_orders_sn'),
    (4, N'sdt_ticket_pass', N'orders_sn',      N'IX_sdt_ticket_pass_orders_sn'),
    (5, N'sdt_ticket_pass', N'order_items_sn', N'IX_sdt_ticket_pass_order_items_sn');

-- 檢查全部目標再執行 DDL。只接受可用、未篩選、第一鍵相符的資料列存放區索引。
-- 包括主鍵、唯一索引及複合索引。僅 INCLUDE 或非首鍵不足以支援此查詢。
UPDATE t
SET ExistingName = usable.name,
    Result = CASE
        WHEN c.column_id IS NULL THEN 'MISSING'
        WHEN EXISTS (SELECT 1 FROM sys.indexes AS x
                     WHERE x.object_id = c.object_id AND x.name = t.ProposedName)
             AND (usable.name IS NULL OR usable.name <> t.ProposedName) THEN 'CONFLICT'
        WHEN usable.name IS NOT NULL THEN 'SKIP'
        ELSE 'CREATE'
    END
FROM @Targets AS t
LEFT JOIN sys.columns AS c
    ON c.object_id = OBJECT_ID(N'dbo.' + QUOTENAME(t.TableName), N'U')
   AND c.name = t.KeyName
OUTER APPLY
(
    SELECT TOP (1) i.name
    FROM sys.indexes AS i
    JOIN sys.index_columns AS k
      ON k.object_id = i.object_id AND k.index_id = i.index_id
    WHERE i.object_id = c.object_id AND k.column_id = c.column_id
      AND k.key_ordinal = 1 AND i.type IN (1, 2)
      AND i.is_disabled = 0 AND i.is_hypothetical = 0 AND i.has_filter = 0
    ORDER BY CASE WHEN i.name = t.ProposedName THEN 0 ELSE 1 END, i.is_primary_key DESC, i.is_unique DESC, i.index_id
) AS usable;

SELECT DB_NAME() AS DatabaseName, TableName, KeyName, ExistingName, ProposedName, Result AS PlannedAction
FROM @Targets ORDER BY Seq;

IF EXISTS (SELECT 1 FROM @Targets WHERE Result IN ('MISSING', 'CONFLICT'))
    THROW 51001, N'請檢查 MISSING 的資料表、欄位或權限，以及 CONFLICT 的同名不適用索引。尚未執行 DDL。', 1;

IF @PreviewOnly = 1 RETURN;

DECLARE @Seq int, @Sql nvarchar(max);
WHILE EXISTS (SELECT 1 FROM @Targets WHERE Result = 'CREATE')
BEGIN
    SELECT TOP (1) @Seq = Seq,
        @Sql = N'CREATE NONCLUSTERED INDEX ' + QUOTENAME(ProposedName)
             + N' ON [dbo].' + QUOTENAME(TableName) + N' (' + QUOTENAME(KeyName) + N');'
    FROM @Targets WHERE Result = 'CREATE' ORDER BY Seq;

    BEGIN TRY
        EXEC sys.sp_executesql @Sql;
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH;

    UPDATE @Targets SET Result = 'CREATED' WHERE Seq = @Seq;
END;

SELECT DB_NAME() AS DatabaseName, TableName, KeyName, COALESCE(ExistingName, ProposedName) AS IndexName, Result
FROM @Targets ORDER BY Seq;
