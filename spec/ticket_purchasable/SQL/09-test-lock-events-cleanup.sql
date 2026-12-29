-- 嚴禁正式機執行。僅清除指定測試。程序中止時用獨立連線在此批次前加
-- DECLARE @RunId uniqueidentifier = '測試暫存目錄所記錄的 GUID';
SET NOCOUNT ON;
IF @@SERVERNAME <> N'LAPTOP-GBB0UO0C' OR DB_NAME() <> N'GymDB' OR @RunId IS NULL
    OR CONVERT(nvarchar(128),SERVERPROPERTY('Edition')) NOT LIKE N'Developer%'
    THROW 51202, 'Local developer test instance and RunId required.', 1;

DECLARE @name sysname=N'GymWave2_'+REPLACE(CONVERT(nvarchar(36),CONVERT(uniqueidentifier,@RunId)),'-','');
DECLARE @sql nvarchar(max);
IF EXISTS (SELECT 1 FROM sys.dm_xe_sessions WHERE name=@name)
BEGIN
    SET @sql=N'ALTER EVENT SESSION '+QUOTENAME(@name)+N' ON SERVER STATE=STOP;';
    EXEC sys.sp_executesql @sql;
END;
IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name=@name)
BEGIN
    SET @sql=N'DROP EVENT SESSION '+QUOTENAME(@name)+N' ON SERVER;';
    EXEC sys.sp_executesql @sql;
END;
SELECT COUNT(*) AS Residual FROM sys.server_event_sessions WHERE name=@name;
