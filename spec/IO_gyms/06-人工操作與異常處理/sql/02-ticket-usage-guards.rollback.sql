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
    IF (SELECT COUNT(*) FROM sys.indexes WHERE object_id=@id AND is_unique=1 AND has_filter=1 AND is_disabled=0
        AND name IN ('UX_usage_initial_consume','UX_usage_reverse_once','UX_usage_reinstate_once')) <> 3
        OR NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id=@id
            AND name='CK_usage_course_action' AND is_disabled=0 AND is_not_trusted=0)
        THROW 51404, 'Expected three unique filtered indexes and a trusted check.', 1;
    -- Only before correction history exists. Stop all writers and verify definitions first.
    EXEC sys.sp_executesql N'
    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log WHERE reinstates_reverse_sn IS NOT NULL
        OR reversed_usage_sn IS NOT NULL OR usage_action = ''Reverse'')
        THROW 51407, ''Correction history exists. Preserve schema and investigate.'', 1;';
    DROP INDEX UX_usage_initial_consume ON dbo.sdt_ticket_usage_log;
    DROP INDEX UX_usage_reverse_once ON dbo.sdt_ticket_usage_log;
    DROP INDEX UX_usage_reinstate_once ON dbo.sdt_ticket_usage_log;
    ALTER TABLE dbo.sdt_ticket_usage_log DROP CONSTRAINT CK_usage_course_action;
    ALTER TABLE dbo.sdt_ticket_usage_log DROP COLUMN reinstates_reverse_sn;
    SELECT @rows AS preserved_rows, @Apply AS apply_requested;
    IF @Apply = 1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
