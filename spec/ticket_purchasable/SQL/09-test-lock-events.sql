-- 嚴禁正式機執行。僅限本機 GymDB 測試，從獨立管理連線傳入
-- @RunId uniqueidentifier、@FirstSpid int、@SecondSpid int。保留 RunId 供異常清理。
-- 測試結束或逾時須執行 09-test-lock-events-cleanup.sql，不可常駐。
SET NOCOUNT ON;
IF @@SERVERNAME <> N'LAPTOP-GBB0UO0C' OR DB_NAME() <> N'GymDB'
    OR CONVERT(int,SERVERPROPERTY('EngineEdition')) <> 3
    OR CONVERT(nvarchar(128),SERVERPROPERTY('Edition')) NOT LIKE N'Developer%'
    THROW 51200, 'Local developer test instance only.', 1;
IF @RunId IS NULL OR @@SPID IN (@FirstSpid,@SecondSpid)
    OR (SELECT COUNT(*) FROM sys.dm_exec_sessions
        WHERE session_id IN (@FirstSpid,@SecondSpid) AND is_user_process=1
          AND database_id=DB_ID() AND original_login_name=ORIGINAL_LOGIN())<>2
    THROW 51201, 'Expected two distinct active test connections.', 1;

DECLARE @name sysname=N'GymWave2_'+REPLACE(CONVERT(nvarchar(36),@RunId),'-','');
-- 本機 lock_resource_type 對照：5 OBJECT、6 PAGE、7 KEY、9 RID、10 APPLICATION、12 HOBT。
-- 限測試 DB 與兩條連線，保留上述資源的全部模式，排除 DATABASE、METADATA、ALLOCATION_UNIT 等雜訊。
DECLARE @event nvarchar(max)=N'(
    SET collect_resource_description=(1)
    ACTION(package0.event_sequence,sqlserver.session_id)
    WHERE ([database_id]=('+CONVERT(nvarchar(12),DB_ID())+N')
        AND ([sqlserver].[session_id]=('+CONVERT(nvarchar(12),CONVERT(int,@FirstSpid))+N')
          OR [sqlserver].[session_id]=('+CONVERT(nvarchar(12),CONVERT(int,@SecondSpid))+N'))
        AND ([resource_type]=(5) OR [resource_type]=(6) OR [resource_type]=(7)
          OR [resource_type]=(9) OR [resource_type]=(10) OR [resource_type]=(12))))';
-- 死結圖由 monitor 產生，不能以 monitor SPID 篩選。由讀取端核對圖中 process 的 DB 與 SPID。
-- 提高預設 1,000 筆的保留上限。記憶體配額不會提高 XML 上限，讀取端仍須檢查
-- truncated、droppedCount、eventCount 與 totalEventsProcessed，缺少事件不得驗收。
DECLARE @sql nvarchar(max)=N'CREATE EVENT SESSION '+QUOTENAME(@name)+N' ON SERVER
    ADD EVENT sqlserver.lock_acquired'+@event+N',
    ADD EVENT sqlserver.lock_released'+@event+N',
    ADD EVENT sqlserver.xml_deadlock_report
    ADD TARGET package0.ring_buffer(SET max_events_limit=(10000), max_memory=(4096))
    WITH (MAX_MEMORY=4096 KB, MAX_DISPATCH_LATENCY=1 SECONDS, STARTUP_STATE=OFF);';
EXEC sys.sp_executesql @sql;
SET @sql=N'ALTER EVENT SESSION '+QUOTENAME(@name)+N' ON SERVER STATE=START;';
EXEC sys.sp_executesql @sql;
