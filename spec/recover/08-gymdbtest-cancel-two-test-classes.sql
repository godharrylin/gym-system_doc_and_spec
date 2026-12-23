-- Explicit user decision: cancel U0000000074's TEST DATA for sessions 11 and 9.
-- This does not assert historical absence. Keep gate evidence and all old rows.
-- Expected changes: 4 items -> Skipped/TEST_DATA_CANCELLED;
-- attendance 12 Pending -> Cancelled; reservation 10 Reserved -> Released.
-- No debit/refund, no ticket/job/profile/gate changes, no deletes.
-- Run against GymDBTest, stop ALL backends using this DB before @apply=1.
-- First run @apply=0, save BEFORE/AFTER results locally, then review before Apply.
IF @@TRANCOUNT<>0 THROW 51500, 'Use a new session without an existing transaction.', 1;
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

DECLARE @apply bit=0;
DECLARE @student nvarchar(50)=N'U0000000074';
DECLARE @operator nvarchar(50)=LEFT(ORIGINAL_LOGIN(),50);
DECLARE @case nvarchar(50)=N'MAINT_20261222_CANCEL_TEST';
DECLARE @now datetime2(3)=DATEADD(HOUR,8,SYSUTCDATETIME());
DECLARE @lockResult int;
DECLARE @beforeCredits int;
DECLARE @targets table
(
    item_sn bigint PRIMARY KEY, job_sn bigint, session_sn int, phase varchar(1),
    attendance_sn int NULL, old_code varchar(60),
    start_at datetime2(3), end_at datetime2(3)
);
INSERT @targets VALUES
(64,21,11,'A',NULL,'CLASS_WORK_REVIEW_REQUIRED','2026-12-21T17:05:00','2026-12-21T17:17:00'),
(68,22,11,'B',NULL,'ATTENDANCE_CONFIRMATION_PENDING','2026-12-21T17:05:00','2026-12-21T17:17:00'),
(75,17, 9,'A',12,'CROSS_DAY_WORK_REVIEW','2026-12-21T17:40:00','2026-12-21T18:35:00'),
(82,18, 9,'B',12,'CROSS_DAY_WORK_REVIEW','2026-12-21T17:40:00','2026-12-21T18:35:00');

IF DB_NAME()<>N'GymDBTest' THROW 51501, 'Wrong database: select GymDBTest.', 1;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC @lockResult=sys.sp_getapplock
        @Resource=N'gym:attendance-calendar',@LockMode='Exclusive',
        @LockOwner='Transaction',@LockTimeout=10000;
    IF @lockResult<0 THROW 51502, 'Could not acquire calendar lock.', 1;

    -- Same owner lock as normal reservation processing, after the calendar lock.
    IF NOT EXISTS (SELECT 1 FROM dbo.sdt_profile WITH (UPDLOCK,HOLDLOCK) WHERE usr_id=@student)
        THROW 51503, 'Expected student profile is missing.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.users WITH (UPDLOCK,HOLDLOCK)
                   WHERE usr_id=@student AND usr_name=N'測試_免費單次票')
        THROW 51504, 'Expected test student changed.', 1;

    SELECT @beforeCredits=credits_remaining
    FROM dbo.sdt_ticket_pass WITH (UPDLOCK,HOLDLOCK)
    WHERE pass_sn=148 AND pass_id='PASS20261216000148' AND owner_id=@student;
    IF @beforeCredits IS NULL OR @beforeCredits<0
        THROW 51505, 'Expected ticket/owner or credit balance changed.', 1;

    IF (SELECT COUNT(*) FROM @targets t
        JOIN dbo.class_processing_job j WITH (UPDLOCK,HOLDLOCK)
          ON j.job_sn=t.job_sn AND j.cls_scdle_arnge_sn=t.session_sn AND j.phase=t.phase
        JOIN dbo.cls_scdle_arnge c WITH (UPDLOCK,HOLDLOCK)
          ON c.cls_scdle_arnge_sn=t.session_sn
        JOIN dbo.class_processing_item i WITH (UPDLOCK,HOLDLOCK)
          ON i.item_sn=t.item_sn AND i.job_sn=t.job_sn AND i.user_id=@student
        WHERE j.class_start_at=t.start_at AND j.class_end_at=t.end_at
          AND c.cls_scdle_arnge_st=t.start_at AND c.cls_scdle_arnge_et=t.end_at
          AND c.cls_scdle_status IN ('Open','Ongoing','Finished')
          AND j.processing_state='NeedsReview'
          AND j.lease_owner IS NULL AND j.lease_token IS NULL AND j.lease_expires_at IS NULL
          AND i.processing_state='NeedsReview' AND i.result_code=t.old_code
          AND i.processing_attempts=1 AND i.completed_at IS NULL
          AND i.blocked_by_item_sn IS NULL AND i.next_attempt_at IS NULL
          AND (i.attendance_sn=t.attendance_sn OR (i.attendance_sn IS NULL AND t.attendance_sn IS NULL))
          AND i.updated_at<=@now AND @now>DATEADD(MINUTE,10,t.end_at))<>4
        THROW 51506, 'Expected four unchanged work items/jobs/schedules.', 1;

    -- Session 11 must still have no attendance, session 9 exactly attendance 12.
    IF (SELECT COUNT(*) FROM dbo.sdt_att_record WITH (UPDLOCK,HOLDLOCK)
        WHERE user_id=@student AND cls_scdle_arnge_sn IN (11,9))<>1
       OR NOT EXISTS (SELECT 1 FROM dbo.sdt_att_record
           WHERE sdt_att_record_sn=12 AND user_id=@student AND cls_scdle_arnge_sn=9
             AND sdt_att_record_status='Pending'
             AND sdt_att_record_ticket_eligibility_state IS NULL
             AND sdt_att_record_ticket_id='PASS20261216000148'
             AND sdt_att_record_upd_date<=@now)
        THROW 51507, 'Attendance changed; do not cancel a confirmed attendance.', 1;

    IF (SELECT COUNT(*) FROM dbo.sdt_ticket_credit_reservation WITH (UPDLOCK,HOLDLOCK)
        WHERE attendance_sn=12)<>1
       OR NOT EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation
           WHERE reservation_sn=10 AND attendance_sn=12 AND pass_sn=148
             AND reserved_credits=1 AND reservation_state='Reserved' AND review_from_state IS NULL
             AND fixed_at IS NULL AND released_at IS NULL AND consumed_at IS NULL
             AND usage_sn IS NULL AND reason_code IS NULL AND reason_message IS NULL
             AND updated_at<=@now)
        THROW 51508, 'Reservation changed; only the original temporary hold can be released.', 1;

    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation r WITH (UPDLOCK,HOLDLOCK)
               WHERE r.reservation_sn<>10 AND
                 ((r.source_type='ClassWorkItem' AND r.source_key IN ('64','75'))
                  OR r.idempotency_key LIKE 'A:64:%' OR r.idempotency_key LIKE 'A:75:%'))
        THROW 51509, 'Additional/orphan reservation history requires review.', 1;
    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log WITH (UPDLOCK,HOLDLOCK) WHERE attendance_sn=12)
        THROW 51510, 'Usage exists. This script never refunds or removes a debit.', 1;

    SELECT N'BEFORE_ITEMS' AS stage,i.* FROM dbo.class_processing_item i
        JOIN @targets t ON t.item_sn=i.item_sn ORDER BY i.item_sn;
    SELECT N'BEFORE_ATTENDANCE' AS stage,a.* FROM dbo.sdt_att_record a WHERE sdt_att_record_sn=12;
    SELECT N'BEFORE_RESERVATION' AS stage,r.* FROM dbo.sdt_ticket_credit_reservation r WHERE reservation_sn=10;
    SELECT N'BEFORE_CREDITS' AS stage,@beforeCredits AS credits_remaining;

    DECLARE @messages table (item_sn bigint PRIMARY KEY,message nvarchar(max));
    INSERT @messages
    SELECT i.item_sn,CONCAT(@case,N'; operator=',@operator,
        N'; user requested cancellation of test participation; no debit/refund.',
        N' Original state=',i.processing_state,N'; code=',i.result_code,
        N'; updated_at=',CONVERT(nvarchar(30),i.updated_at,126),N'; message=',i.result_message)
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn;
    IF EXISTS (SELECT 1 FROM @messages WHERE DATALENGTH(message)>2000)
        THROW 51511, 'Item audit text exceeds nvarchar(1000).', 1;

    DECLARE @remark nvarchar(max),@releaseReason nvarchar(max);
    SELECT @remark=CONCAT(COALESCE(sdt_att_record_remark,N''),N' | ',@case,N'; operator=',@operator,
        N'; cancel TEST participation, not a finding of historical absence.',
        N' Original status=',sdt_att_record_status,
        N'; updated_at=',CONVERT(nvarchar(30),sdt_att_record_upd_date,126),
        N'; source=',sdt_att_record_upd_source,N'; staff=',sdt_att_record_upd_by_staff)
    FROM dbo.sdt_att_record WHERE sdt_att_record_sn=12;
    IF COL_LENGTH(N'dbo.sdt_att_record',N'sdt_att_record_remark') IS NULL
       OR (COL_LENGTH(N'dbo.sdt_att_record',N'sdt_att_record_remark')<>-1
           AND DATALENGTH(@remark)>COL_LENGTH(N'dbo.sdt_att_record',N'sdt_att_record_remark'))
        THROW 51512, 'Attendance audit text exceeds deployed remark column.', 1;
    SELECT @releaseReason=CONCAT(@case,N'; operator=',@operator,
        N'; release temporary TEST hold, no debit/refund; original state=Reserved; updated_at=',
        CONVERT(nvarchar(30),updated_at,126),N'; original reason=NULL.')
    FROM dbo.sdt_ticket_credit_reservation WHERE reservation_sn=10;
    IF DATALENGTH(@releaseReason)>2000 THROW 51513, 'Reservation audit text too long.', 1;

    DECLARE @changed table (kind varchar(20),sn bigint,PRIMARY KEY(kind,sn));
    UPDATE dbo.sdt_ticket_credit_reservation
    SET reservation_state='Released',released_at=@now,updated_at=@now,
        reason_code='TEST_DATA_CANCELLED',reason_message=@releaseReason
    OUTPUT 'reservation',inserted.reservation_sn INTO @changed(kind,sn)
    WHERE reservation_sn=10 AND attendance_sn=12 AND pass_sn=148 AND reservation_state='Reserved';

    UPDATE dbo.sdt_att_record
    SET sdt_att_record_status='Cancelled',sdt_att_record_remark=@remark,
        sdt_att_record_upd_source=N'Maintenance_SQL',sdt_att_record_upd_by_staff=@operator,
        sdt_att_record_upd_date=@now
    OUTPUT 'attendance',inserted.sdt_att_record_sn INTO @changed(kind,sn)
    WHERE sdt_att_record_sn=12 AND user_id=@student AND cls_scdle_arnge_sn=9 AND sdt_att_record_status='Pending';

    UPDATE i
    SET processing_state='Skipped',result_code='TEST_DATA_CANCELLED',result_message=m.message,
        completed_at=@now,updated_at=@now
    OUTPUT 'item',inserted.item_sn INTO @changed(kind,sn)
    FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
    JOIN @messages m ON m.item_sn=i.item_sn;

    IF (SELECT COUNT(*) FROM @changed)<>6
       OR EXISTS (SELECT 'item',item_sn FROM @targets
                  UNION ALL SELECT 'attendance',12 UNION ALL SELECT 'reservation',10
                  EXCEPT SELECT kind,sn FROM @changed)
        THROW 51514, 'Unexpected updated rows. Entire operation rolled back.', 1;
    IF (SELECT COUNT(*) FROM dbo.class_processing_item i JOIN @targets t ON t.item_sn=i.item_sn
        JOIN @messages m ON m.item_sn=i.item_sn
        WHERE i.processing_state='Skipped' AND i.result_code='TEST_DATA_CANCELLED'
          AND i.result_message=m.message AND i.completed_at=@now AND i.updated_at=@now)<>4
       OR NOT EXISTS (SELECT 1 FROM dbo.sdt_att_record WHERE sdt_att_record_sn=12
                      AND sdt_att_record_status='Cancelled' AND sdt_att_record_remark=@remark)
       OR NOT EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation WHERE reservation_sn=10
                      AND reservation_state='Released' AND released_at=@now AND usage_sn IS NULL)
       OR NOT EXISTS (SELECT 1 FROM dbo.sdt_ticket_pass WHERE pass_sn=148 AND owner_id=@student
                      AND credits_remaining=@beforeCredits)
       OR EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log WHERE attendance_sn=12)
        THROW 51515, 'Postcondition failed. Entire operation rolled back.', 1;

    SELECT N'AFTER_ITEMS_IN_TRANSACTION' AS stage,i.* FROM dbo.class_processing_item i
        JOIN @targets t ON t.item_sn=i.item_sn ORDER BY i.item_sn;
    SELECT N'AFTER_ATTENDANCE_IN_TRANSACTION' AS stage,a.* FROM dbo.sdt_att_record a WHERE sdt_att_record_sn=12;
    SELECT N'AFTER_RESERVATION_IN_TRANSACTION' AS stage,r.* FROM dbo.sdt_ticket_credit_reservation r WHERE reservation_sn=10;

    IF @apply=1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;
    SELECT CASE WHEN @apply=1 THEN N'COMMITTED: 4 items skipped, attendance 12 cancelled, reservation 10 released; no debit/refund.'
                ELSE N'PREVIEW ROLLED BACK: no persistent changes.' END AS result;
    SELECT N'PERSISTED_ITEMS' AS stage,i.* FROM dbo.class_processing_item i
        JOIN @targets t ON t.item_sn=i.item_sn ORDER BY i.item_sn;
    SELECT N'PERSISTED_ATTENDANCE' AS stage,a.* FROM dbo.sdt_att_record a WHERE sdt_att_record_sn=12;
    SELECT N'PERSISTED_RESERVATION' AS stage,r.* FROM dbo.sdt_ticket_credit_reservation r WHERE reservation_sn=10;
    SELECT N'PERSISTED_CREDITS' AS stage,credits_remaining FROM dbo.sdt_ticket_pass
        WHERE pass_sn=148 AND owner_id=@student;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
