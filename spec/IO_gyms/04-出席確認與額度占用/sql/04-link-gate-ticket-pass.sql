-- Entry-time ticket identity. Never backfill from mutable attendance history.
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'GymDB'
    THROW 51040, 'Expected GymDB. No changes applied.', 1;
IF OBJECT_ID(N'dbo.device_record', N'U') IS NULL
    OR COL_LENGTH(N'dbo.device_record', N'attendance_sn') IS NULL
    THROW 51041, 'Gate attendance context is required.', 1;

BEGIN TRY
    BEGIN TRANSACTION;
    IF COL_LENGTH(N'dbo.device_record', N'ticket_pass_id') IS NULL
        ALTER TABLE dbo.device_record ADD ticket_pass_id NVARCHAR(50) NULL;

    IF NOT EXISTS (
        SELECT 1 FROM sys.columns
        WHERE object_id = OBJECT_ID(N'dbo.device_record') AND name = N'ticket_pass_id'
          AND user_type_id = TYPE_ID(N'nvarchar') AND max_length = 100
          AND is_nullable = 1 AND is_computed = 0 AND default_object_id = 0
    )
        THROW 51042, 'Incompatible ticket_pass_id. Inspect the existing column.', 1;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
