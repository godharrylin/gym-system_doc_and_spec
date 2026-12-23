-- Case 2026-12-22: close only three B items whose matching A was skipped.
-- Run against GymDBTest. Stop every backend sharing this DB before Apply.
-- @apply=0 previews changes inside a transaction and rolls them back.
-- @apply=1 commits exactly three item updates. No job, ticket, attendance,
-- reservation, usage or gate rows are modified. Save the result sets locally.
-- Excluded: items 3/4 (A/B time mismatch), 64/68/75/82 (attendance review).
-- Revised after SSMS error 4083: count UPDATE OUTPUT, not @@ROWCOUNT.
-- Refuse an existing user transaction before any table-variable INSERT; disable
-- implicit transactions so preview/commit cannot leave an outer transaction open.
IF @@TRANCOUNT <> 0
    THROW 51401, 'Use a new session without an existing transaction.', 1;
SET IMPLICIT_TRANSACTIONS OFF;
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_WARNINGS ON;
SET ANSI_PADDING ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;

DECLARE @apply bit = 0;
DECLARE @operator nvarchar(128) = ORIGINAL_LOGIN();
DECLARE @now datetime2(3) = DATEADD(HOUR, 8, SYSUTCDATETIME());
DECLARE @lockResult int;
DECLARE @case nvarchar(50) = N'MAINT_20261222_SKIPPED_A';
DECLARE @targets table
(
    item_sn bigint PRIMARY KEY, job_sn bigint, a_job_sn bigint, a_item_sn bigint,
    user_id nvarchar(50), session_sn int,
    class_start_at datetime2(3), class_end_at datetime2(3)
);
INSERT @targets VALUES
(59,20,19,55,N'U0000000009',10,'2026-12-21T16:20:00','2026-12-21T16:32:00'),
(67,22,21,63,N'U0000000009',11,'2026-12-21T17:05:00','2026-12-21T17:17:00'),
(79,18,17,72,N'U0000000009', 9,'2026-12-21T17:40:00','2026-12-21T18:35:00');

IF DB_NAME() <> N'GymDBTest'
    THROW 51400, 'Wrong database: select GymDBTest before running.', 1;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC @lockResult = sys.sp_getapplock
        @Resource=N'gym:attendance-calendar', @LockMode='Exclusive',
        @LockOwner='Transaction', @LockTimeout=10000;
    IF @lockResult < 0
        THROW 51402, 'Could not acquire attendance calendar lock.', 1;

    -- Require both A and B snapshots to match the original, unchanged schedule.
    -- A job may be NeedsReview for another student; validate this student's item.
    IF (SELECT COUNT(*) FROM @targets t
        JOIN dbo.cls_scdle_arnge c WITH (UPDLOCK,HOLDLOCK)
          ON c.cls_scdle_arnge_sn=t.session_sn
        JOIN dbo.class_processing_job aj WITH (UPDLOCK,HOLDLOCK)
          ON aj.job_sn=t.a_job_sn AND aj.cls_scdle_arnge_sn=t.session_sn AND aj.phase='A'
        JOIN dbo.class_processing_job bj WITH (UPDLOCK,HOLDLOCK)
          ON bj.job_sn=t.job_sn AND bj.cls_scdle_arnge_sn=t.session_sn AND bj.phase='B'
        JOIN dbo.class_processing_item ai WITH (UPDLOCK,HOLDLOCK)
          ON ai.item_sn=t.a_item_sn AND ai.job_sn=aj.job_sn AND ai.user_id=t.user_id
        JOIN dbo.class_processing_item bi WITH (UPDLOCK,HOLDLOCK)
          ON bi.item_sn=t.item_sn AND bi.job_sn=bj.job_sn AND bi.user_id=t.user_id
        WHERE c.cls_scdle_arnge_st=t.class_start_at AND c.cls_scdle_arnge_et=t.class_end_at
          AND c.cls_scdle_status IN ('Open','Ongoing','Finished')
          AND aj.class_start_at=t.class_start_at AND aj.class_end_at=t.class_end_at
          AND bj.class_start_at=t.class_start_at AND bj.class_end_at=t.class_end_at
          AND aj.processing_state IN ('Completed','NeedsReview')
          AND bj.processing_state='NeedsReview'
          AND aj.lease_owner IS NULL AND aj.lease_token IS NULL AND aj.lease_expires_at IS NULL
          AND bj.lease_owner IS NULL AND bj.lease_token IS NULL AND bj.lease_expires_at IS NULL
          AND ai.processing_state='Skipped' AND ai.result_code='NOT_PRESENT_AT_CUTOFF'
          AND ai.attendance_sn IS NULL AND ai.completed_at IS NOT NULL
          AND bi.processing_state='NeedsReview' AND bi.result_code='CROSS_DAY_WORK_REVIEW'
          AND bi.processing_attempts=1 AND bi.attendance_sn IS NULL
          AND bi.blocked_by_item_sn IS NULL AND bi.next_attempt_at IS NULL
          AND bi.completed_at IS NULL AND bi.updated_at<=@now
          AND @now>DATEADD(MINUTE,10,t.class_end_at)) <> 3
        THROW 51403, 'Expected three unchanged matching A/B items and schedules. No updates applied.', 1;

    -- Do not infer absence from the item's null attendance reference alone.
    IF EXISTS (SELECT 1 FROM dbo.sdt_att_record a WITH (UPDLOCK,HOLDLOCK)
               JOIN @targets t ON a.user_id=t.user_id AND a.cls_scdle_arnge_sn=t.session_sn)
        THROW 51404, 'An actual attendance exists. Review its reservation and usage instead.', 1;

    -- These tables have no foreign keys: also reject a stranded A reservation
    -- even when its attendance row has disappeared.
    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation r WITH (UPDLOCK,HOLDLOCK)
               JOIN @targets t ON
                 (r.source_type='ClassWorkItem' AND r.source_key=CONVERT(nvarchar(64),t.a_item_sn))
                 OR r.idempotency_key LIKE CONCAT(N'A:',t.a_item_sn,N':%'))
        THROW 51407, 'An A reservation history exists without its attendance. Review instead.', 1;

    SELECT N'BEFORE' AS stage,i.*
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    ORDER BY i.item_sn;

    -- Keep all original reasons plus the old changed-field values in the new
    -- message. Preserve attempts and first/last execution timestamps untouched.
    DECLARE @messages table (item_sn bigint PRIMARY KEY, message nvarchar(max));
    INSERT @messages
    SELECT i.item_sn, CONCAT(@case,N'; operator=',@operator,
        N'; A=Skipped/NOT_PRESENT_AT_CUTOFF; no attendance; no debit.',
        N' Original state=',i.processing_state,N'; code=',i.result_code,
        N'; updated_at=',CONVERT(nvarchar(30),i.updated_at,126),
        N'; message=',i.result_message)
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn;
    IF EXISTS (SELECT 1 FROM @messages WHERE DATALENGTH(message)>2000)
        THROW 51405, 'Audit message would exceed nvarchar(1000); no changes applied.', 1;

    DECLARE @updated table (item_sn bigint PRIMARY KEY);
    UPDATE i
    SET processing_state='Skipped', result_code='NO_CONFIRMED_ATTENDANCE',
        result_message=m.message, completed_at=@now, updated_at=@now
    OUTPUT inserted.item_sn INTO @updated(item_sn)
    FROM dbo.class_processing_item i
    JOIN @targets t ON t.item_sn=i.item_sn AND t.job_sn=i.job_sn AND t.user_id=i.user_id
    JOIN @messages m ON m.item_sn=i.item_sn;
    IF (SELECT COUNT(*) FROM @updated)<>3
       OR EXISTS (SELECT item_sn FROM @targets EXCEPT SELECT item_sn FROM @updated)
        THROW 51406, 'Unexpected update count. All updates rolled back.', 1;

    IF (SELECT COUNT(*) FROM dbo.class_processing_item i
        JOIN @targets t ON t.item_sn=i.item_sn AND t.job_sn=i.job_sn AND t.user_id=i.user_id
        JOIN @messages m ON m.item_sn=i.item_sn
        WHERE i.processing_state='Skipped' AND i.result_code='NO_CONFIRMED_ATTENDANCE'
          AND i.result_message=m.message AND i.completed_at=@now AND i.updated_at=@now)<>3
        THROW 51408, 'Updated rows did not retain expected state. All updates rolled back.', 1;

    SELECT N'AFTER_IN_TRANSACTION' AS stage,i.*
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    ORDER BY i.item_sn;

    -- Preserve aggregate jobs: other students in those classes remain unresolved.
    IF @apply=1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;

    SELECT CASE WHEN @apply=1 THEN N'COMMITTED: 3 items skipped; no debit.'
                ELSE N'PREVIEW ROLLED BACK: no persistent changes.' END AS result;
    SELECT N'PERSISTED_STATE' AS stage,i.*
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    ORDER BY i.item_sn;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
