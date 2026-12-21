-- Use a dedicated connection. Preview rolls back. Never rewrite existing jobs.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LOCK_TIMEOUT 5000;
IF DB_NAME() <> 'GymDB' OR @@TRANCOUNT <> 0 THROW 51000, 'Expected GymDB and no active transaction.', 1;
DECLARE @Apply bit = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    SELECT phase, processing_state, COUNT_BIG(*) AS jobs
    FROM dbo.class_processing_job WITH (TABLOCKX,HOLDLOCK) GROUP BY phase, processing_state;
    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
        WHERE parent_object_id=OBJECT_ID('dbo.class_processing_job')
          AND name='CK_class_processing_job_schedule' AND is_disabled=0 AND is_not_trusted=0
          AND CHARINDEX('[scheduled_at]=[class_end_at]',definition)>0
          AND CHARINDEX('dateadd(minute,(10),[class_end_at])',definition)>0
          AND CHARINDEX('dateadd(minute,(10),[class_start_at])',definition)>0)
        THROW 51001, 'Unexpected schedule constraint. Inspect before applying.', 1;
    IF EXISTS (SELECT 1 FROM dbo.class_processing_job WHERE phase='B' AND scheduled_at=class_end_at)
        THROW 51002, 'Immediate settlement jobs exist. Cannot restore legacy constraint.', 1;
    ALTER TABLE dbo.class_processing_job DROP CONSTRAINT CK_class_processing_job_schedule;
    ALTER TABLE dbo.class_processing_job WITH CHECK ADD CONSTRAINT CK_class_processing_job_schedule
        CHECK (class_end_at > class_start_at AND (
            (phase='A' AND scheduled_at=DATEADD(MINUTE,10,class_start_at)) OR
            (phase='B' AND scheduled_at=DATEADD(MINUTE,10,class_end_at))));
    SELECT definition,is_disabled,is_not_trusted FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID('dbo.class_processing_job') AND name='CK_class_processing_job_schedule';
    IF @Apply=1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
