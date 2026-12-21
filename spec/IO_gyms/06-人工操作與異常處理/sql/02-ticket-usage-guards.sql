-- Draft for GymDB. Standalone batch. Default: preview and roll back.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS, ANSI_PADDING, ANSI_WARNINGS, ARITHABORT, CONCAT_NULL_YIELDS_NULL, QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
DECLARE @Apply bit = 0;
IF @@TRANCOUNT <> 0 OR DB_NAME() <> N'GymDB'
    THROW 51400, 'Expected standalone session in GymDB.', 1;
DECLARE @id int = OBJECT_ID(N'dbo.sdt_ticket_usage_log', N'U');
IF @id IS NULL THROW 51401, 'Usage table missing.', 1;

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @rows bigint;
    SELECT @rows = COUNT_BIG(*) FROM dbo.sdt_ticket_usage_log WITH (TABLOCKX, HOLDLOCK);
    IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id=@id AND name='reinstates_reverse_sn')
        THROW 51402, 'Already applied or partial migration. Inspect before retrying.', 1;
    IF (SELECT COUNT(*) FROM sys.columns WHERE object_id=@id AND
        ((name IN ('attendance_sn','reversed_usage_sn','usage_sn') AND TYPE_NAME(user_type_id)='int')
         OR (name='usage_action' AND TYPE_NAME(user_type_id)='varchar' AND max_length>=7)
         OR (name='usage_type' AND TYPE_NAME(user_type_id)='nvarchar'))) <> 5
        THROW 51403, 'Unexpected usage schema.', 1;

    -- Existing corrections need a separate history review. Never infer missing links.
    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log WHERE reversed_usage_sn IS NOT NULL
        OR (attendance_sn IS NULL AND usage_action IS NOT NULL)
        OR (attendance_sn IS NOT NULL AND (usage_action IS NULL OR usage_action <> 'Consume')))
        THROW 51405, 'Review legacy actions or correction history first.', 1;
    IF EXISTS (SELECT attendance_sn FROM dbo.sdt_ticket_usage_log WHERE attendance_sn IS NOT NULL
        GROUP BY attendance_sn HAVING COUNT_BIG(*) > 1)
        THROW 51406, 'Duplicate initial charges. No automatic cleanup.', 1;

    ALTER TABLE dbo.sdt_ticket_usage_log ADD reinstates_reverse_sn int NULL;
    -- Compile after ADD. Explicit null tests prevent UNKNOWN from passing the check.
    EXEC sys.sp_executesql N'
    ALTER TABLE dbo.sdt_ticket_usage_log WITH CHECK ADD CONSTRAINT CK_usage_course_action CHECK (
        (attendance_sn IS NULL AND usage_action IS NULL AND reversed_usage_sn IS NULL AND reinstates_reverse_sn IS NULL)
        OR (attendance_sn IS NOT NULL AND usage_action IS NOT NULL AND (
            (usage_action = ''Consume'' AND reversed_usage_sn IS NULL AND
                (reinstates_reverse_sn IS NULL OR (usage_type IS NOT NULL AND usage_type = N''Manual''
                    AND reinstates_reverse_sn > 0 AND reinstates_reverse_sn <> usage_sn)))
            OR (usage_action = ''Reverse'' AND reversed_usage_sn IS NOT NULL
                AND reversed_usage_sn > 0 AND reversed_usage_sn <> usage_sn AND reinstates_reverse_sn IS NULL)
        ))
    );
    CREATE UNIQUE INDEX UX_usage_initial_consume ON dbo.sdt_ticket_usage_log(attendance_sn)
        WHERE attendance_sn IS NOT NULL AND usage_action = ''Consume'' AND reinstates_reverse_sn IS NULL;
    CREATE UNIQUE INDEX UX_usage_reverse_once ON dbo.sdt_ticket_usage_log(reversed_usage_sn)
        WHERE reversed_usage_sn IS NOT NULL;
    CREATE UNIQUE INDEX UX_usage_reinstate_once ON dbo.sdt_ticket_usage_log(reinstates_reverse_sn)
        WHERE reinstates_reverse_sn IS NOT NULL;';
    IF (SELECT COUNT(*) FROM sys.indexes WHERE object_id=@id AND is_unique=1 AND has_filter=1 AND is_disabled=0
        AND name IN ('UX_usage_initial_consume','UX_usage_reverse_once','UX_usage_reinstate_once')) <> 3
        OR NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id=@id
            AND name='CK_usage_course_action' AND is_disabled=0 AND is_not_trusted=0)
        THROW 51404, 'Expected three unique filtered indexes and a trusted check.', 1;
    SELECT @rows AS preserved_rows, @Apply AS apply_requested;
    IF @Apply = 1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
