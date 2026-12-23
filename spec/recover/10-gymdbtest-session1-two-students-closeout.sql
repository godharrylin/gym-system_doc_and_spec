-- Case 2026-12-22: close B items 3 and 4 using reviewed denied-only gate evidence.
-- User confirmed session 1 was rescheduled. Preserve A=17:40/18:40 and
-- B/current=17:35/18:30; do NOT change either snapshot or rerun old A/B.
-- Original A was Skipped; all five gate records on 2026-12-16 were Denied,
-- affects_presence=0, with no corrections or attendance. Verify again in this transaction.
-- @apply=0 is preview/rollback; @apply=1 updates exactly TWO B items, no debit.
-- Stop all backends using GymDBTest before Apply; save BEFORE/AFTER result sets.
-- No job, schedule, ticket, attendance, reservation, usage or gate changes/deletes.
IF @@TRANCOUNT <> 0
    THROW 51711, 'Use a new session without an existing transaction.', 1;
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
DECLARE @case nvarchar(50) = N'MAINT_20261222_SESSION1_AB_TIMES';
DECLARE @targets table
(
    item_sn bigint PRIMARY KEY, job_sn bigint, a_job_sn bigint, a_item_sn bigint,
    user_id nvarchar(50), session_sn int,
    class_start_at datetime2(3), class_end_at datetime2(3)
);
INSERT @targets VALUES
(3,2,1,1,N'U0000000009',1,'2026-12-16T17:35:00','2026-12-16T18:30:00'),
(4,2,1,2,N'U0000000016',1,'2026-12-16T17:35:00','2026-12-16T18:30:00');

DECLARE @gates table
(device_record_sn int PRIMARY KEY,user_id nvarchar(50),requested_at datetime2(3),responded_at datetime2(3),result_code varchar(60));
INSERT @gates VALUES
(3,N'U0000000009','2026-12-16T17:24:41.910','2026-12-16T17:24:41.927','CLASS_PROCESSING_NOT_ENABLED'),
(4,N'U0000000016','2026-12-16T17:25:05.230','2026-12-16T17:25:05.237','CLASS_PROCESSING_NOT_ENABLED'),
(5,N'U0000000016','2026-12-16T17:25:22.030','2026-12-16T17:25:22.032','CLASS_PROCESSING_NOT_ENABLED'),
(6,N'U0000000016','2026-12-16T19:00:05.857','2026-12-16T19:00:05.904','CLASS_WINDOW_CLOSED'),
(7,N'U0000000016','2026-12-16T19:00:35.897','2026-12-16T19:00:35.906','CLASS_WINDOW_CLOSED');

IF DB_NAME() <> N'GymDBTest'
    THROW 51710, 'Wrong database: select GymDBTest before running.', 1;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC @lockResult = sys.sp_getapplock
        @Resource=N'gym:attendance-calendar', @LockMode='Exclusive',
        @LockOwner='Transaction', @LockTimeout=10000;
    IF @lockResult < 0
        THROW 51712, 'Could not acquire attendance calendar lock.', 1;

    -- Verify the exact reviewed reschedule mismatch; preserve it without alteration.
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
          AND aj.class_start_at='2026-12-16T17:40:00' AND aj.class_end_at='2026-12-16T18:40:00'
          AND bj.class_start_at=t.class_start_at AND bj.class_end_at=t.class_end_at
          AND aj.processing_state='Completed'
          AND bj.processing_state='NeedsReview'
          AND aj.lease_owner IS NULL AND aj.lease_token IS NULL AND aj.lease_expires_at IS NULL
          AND bj.lease_owner IS NULL AND bj.lease_token IS NULL AND bj.lease_expires_at IS NULL
          AND ai.processing_state='Skipped' AND ai.result_code='NOT_PRESENT_AT_CUTOFF'
          AND ai.attendance_sn IS NULL AND ai.completed_at IS NOT NULL
          AND bi.processing_state='NeedsReview' AND bi.result_code='CROSS_DAY_WORK_REVIEW'
          AND bi.processing_attempts=1 AND bi.attendance_sn IS NULL
          AND bi.blocked_by_item_sn IS NULL AND bi.next_attempt_at IS NULL
          AND bi.completed_at IS NULL AND bi.updated_at<=@now
          AND @now>DATEADD(MINUTE,10,t.class_end_at)) <> 2
        THROW 51713, 'Expected two unchanged reviewed A/B items and schedule snapshots. No updates applied.', 1;

    -- Do not infer absence from the item's null attendance reference alone.
    IF EXISTS (SELECT 1 FROM dbo.sdt_att_record a WITH (UPDLOCK,HOLDLOCK)
               JOIN @targets t ON a.user_id=t.user_id AND a.cls_scdle_arnge_sn=t.session_sn)
        THROW 51714, 'An actual attendance exists. Review its reservation and usage instead.', 1;

    -- These tables have no foreign keys: also reject a stranded A reservation
    -- even when its attendance row has disappeared.
    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation r WITH (UPDLOCK,HOLDLOCK)
               JOIN @targets t ON
                 (r.source_type='ClassWorkItem' AND r.source_key=CONVERT(nvarchar(64),t.a_item_sn))
                 OR r.idempotency_key LIKE CONCAT(N'A:',t.a_item_sn,N':%'))
        THROW 51717, 'An A reservation history exists without its attendance. Review instead.', 1;

    -- Recheck ALL same-day events, not just the five previously copied rows.
    IF (SELECT COUNT(*) FROM dbo.device_record d WITH (UPDLOCK,HOLDLOCK)
        WHERE d.usr_id IN (SELECT user_id FROM @targets)
          AND ((d.responded_at>='2026-12-16' AND d.responded_at<'2026-12-17')
            OR (d.requested_at>='2026-12-16' AND d.requested_at<'2026-12-17')
            OR (d.device_record_dt>='2026-12-16' AND d.device_record_dt<'2026-12-17')))<>5
        THROW 51700, 'Same-day gate evidence changed. No updates applied.', 1;
    IF (SELECT COUNT(*) FROM @gates e
        JOIN dbo.device_record d WITH (UPDLOCK,HOLDLOCK)
          ON d.device_record_sn=e.device_record_sn AND d.usr_id=e.user_id
        WHERE d.direction=1 AND d.outcome='Denied' AND d.identity_kind='Student'
          AND d.affects_presence=0 AND d.is_simulated=0 AND d.attendance_sn IS NULL
          AND d.requested_at=e.requested_at AND d.responded_at=e.responded_at
          AND d.result_code=e.result_code)<>5
        THROW 51701, 'Expected five unchanged Denied events. No updates applied.', 1;
    IF EXISTS (SELECT 1 FROM dbo.sdt_presence_correction_log WITH (UPDLOCK,HOLDLOCK)
               WHERE user_id IN (SELECT user_id FROM @targets)
                 AND corrected_at>='2026-12-16' AND corrected_at<'2026-12-17')
        THROW 51702, 'Manual presence correction exists. Review instead.', 1;

    SELECT N'REVIEWED_GATE_EVIDENCE' AS stage,d.device_record_sn,d.usr_id,d.direction,
        d.outcome,d.affects_presence,d.requested_at,d.responded_at,d.result_code
    FROM dbo.device_record d JOIN @gates e ON e.device_record_sn=d.device_record_sn
    ORDER BY d.device_record_sn;

    SELECT N'BEFORE' AS stage,i.*
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    ORDER BY i.item_sn;

    -- Keep all original reasons plus the old changed-field values in the new
    -- message. Preserve attempts and first/last execution timestamps untouched.
    DECLARE @messages table (item_sn bigint PRIMARY KEY, message nvarchar(max));
    INSERT @messages
    SELECT i.item_sn, CONCAT(@case,N'; operator=',@operator,
        N'; A=Skipped; A17:40/18:40 vs B17:35/18:30 preserved; 5 Denied-only gate records and no manual corrections on 2026-12-16; no attendance/debit.',
        N' Original state=',i.processing_state,N'; code=',i.result_code,
        N'; updated_at=',CONVERT(nvarchar(30),i.updated_at,126),
        N'; message=',i.result_message)
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn;
    IF EXISTS (SELECT 1 FROM @messages WHERE DATALENGTH(message)>2000)
        THROW 51715, 'Audit message would exceed nvarchar(1000); no changes applied.', 1;

    DECLARE @updated table (item_sn bigint PRIMARY KEY);
    UPDATE i
    SET processing_state='Skipped', result_code='NO_CONFIRMED_ATTENDANCE',
        result_message=m.message, completed_at=@now, updated_at=@now
    OUTPUT inserted.item_sn INTO @updated(item_sn)
    FROM dbo.class_processing_item i
    JOIN @targets t ON t.item_sn=i.item_sn AND t.job_sn=i.job_sn AND t.user_id=i.user_id
    JOIN @messages m ON m.item_sn=i.item_sn;
    IF (SELECT COUNT(*) FROM @updated)<>2
       OR EXISTS (SELECT item_sn FROM @targets EXCEPT SELECT item_sn FROM @updated)
        THROW 51716, 'Unexpected update count. All updates rolled back.', 1;

    IF (SELECT COUNT(*) FROM dbo.class_processing_item i
        JOIN @targets t ON t.item_sn=i.item_sn AND t.job_sn=i.job_sn AND t.user_id=i.user_id
        JOIN @messages m ON m.item_sn=i.item_sn
        WHERE i.processing_state='Skipped' AND i.result_code='NO_CONFIRMED_ATTENDANCE'
          AND i.result_message=m.message AND i.completed_at=@now AND i.updated_at=@now)<>2
        THROW 51718, 'Updated rows did not retain expected state. All updates rolled back.', 1;

    SELECT N'AFTER_IN_TRANSACTION' AS stage,i.*
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    ORDER BY i.item_sn;

    -- Preserve aggregate jobs: other students in those classes remain unresolved.
    IF @apply=1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;

    SELECT CASE WHEN @apply=1 THEN N'COMMITTED: 2 items skipped; no debit; original A/B snapshots preserved.'
                ELSE N'PREVIEW ROLLED BACK: no persistent changes.' END AS result;
    SELECT N'PERSISTED_STATE' AS stage,i.*
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    ORDER BY i.item_sn;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
