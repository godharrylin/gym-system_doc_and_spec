-- One-time GymDBTest maintenance for attendance 4, 2026-12-16.
-- Review the original gate, pass, attendance, and work records before execution.
-- This resolves only this student's items. Other students and job-level NeedsReview remain unchanged.
USE GymDBTest;
SET XACT_ABORT ON;
SET NOCOUNT ON;

-- First run with 0 to validate and preview inside a rolled-back transaction.
-- Set to 1 only after reviewing the preview and authorizing the maintenance write.
DECLARE @apply bit = 0;
DECLARE @now datetime2(3) = CONVERT(datetime2(3), DATEADD(HOUR, 8, SYSUTCDATETIME()));
DECLARE @operator nvarchar(50) = LEFT(ORIGINAL_LOGIN(), 50);
DECLARE @studentId nvarchar(50);
DECLARE @lockResult int;

BEGIN TRY
    BEGIN TRANSACTION;

    IF DB_NAME() <> N'GymDBTest'
        THROW 51200, 'Wrong database.', 1;

    EXEC @lockResult = sys.sp_getapplock
        @Resource = 'gym:attendance-calendar', @LockMode = 'Exclusive',
        @LockOwner = 'Transaction', @LockTimeout = 10000;
    IF @lockResult < 0
        THROW 51201, 'Could not acquire attendance calendar lock.', 1;

    SELECT @studentId = user_id
    FROM dbo.sdt_att_record WITH (UPDLOCK, HOLDLOCK)
    WHERE sdt_att_record_sn = 4;
    IF @studentId IS NULL
        THROW 51202, 'Attendance 4 is missing.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.sdt_profile WITH (UPDLOCK, HOLDLOCK)
                   WHERE usr_id = @studentId)
        THROW 51203, 'Student profile is missing.', 1;

    IF (SELECT COUNT(*) FROM dbo.cls_scdle_arnge WITH (UPDLOCK, HOLDLOCK)
        WHERE (cls_scdle_arnge_sn = 3 AND cls_scdle_arnge_st = '2026-12-16T18:40:00'
               AND cls_scdle_arnge_et = '2026-12-16T19:35:00' AND cls_scdle_status <> 'Cancel')
           OR (cls_scdle_arnge_sn = 4 AND cls_scdle_arnge_st = '2026-12-16T19:45:00'
               AND cls_scdle_arnge_et = '2026-12-16T20:40:00' AND cls_scdle_status <> 'Cancel')) <> 2
        THROW 51204, 'Schedule changed.', 1;

    IF NOT EXISTS (
        SELECT 1 FROM dbo.sdt_att_record
        WHERE sdt_att_record_sn = 4 AND user_id = @studentId AND cls_scdle_arnge_sn = 4
          AND sdt_att_record_status = 'Pending'
          AND sdt_att_record_ticket_eligibility_state IS NULL
          AND sdt_att_record_ticket_id = 'PASS20260602000038'
          AND sdt_att_record_chk_in_time = '2026-12-16T19:52:19.333'
          AND sdt_att_record_chk_out_time IS NULL
          AND sdt_att_record_check_in_evidence_source IS NULL
          AND sdt_att_record_check_in_evidence_sn IS NULL)
        THROW 51205, 'Attendance changed.', 1;

    IF EXISTS (SELECT 1 FROM dbo.sdt_att_record AS a
               JOIN dbo.cls_scdle_arnge AS s ON s.cls_scdle_arnge_sn = a.cls_scdle_arnge_sn
               WHERE a.user_id = @studentId AND a.sdt_att_record_sn <> 4
                 AND s.cls_scdle_date = '2026-12-16')
        THROW 51206, 'Another same-day attendance needs review.', 1;

    IF (SELECT COUNT(*)
        FROM dbo.class_processing_job AS j WITH (UPDLOCK, HOLDLOCK)
        JOIN (VALUES (5, 3, 'A'), (6, 3, 'B'), (7, 4, 'A'), (8, 4, 'B'))
             AS e(job_sn, session_sn, phase)
          ON j.job_sn = e.job_sn AND j.cls_scdle_arnge_sn = e.session_sn AND j.phase = e.phase
        JOIN dbo.cls_scdle_arnge AS s ON s.cls_scdle_arnge_sn = j.cls_scdle_arnge_sn
        WHERE j.processing_state = 'NeedsReview'
          AND j.class_start_at = s.cls_scdle_arnge_st
          AND j.class_end_at = s.cls_scdle_arnge_et) <> 4
        THROW 51207, 'Job states changed.', 1;

    IF (SELECT COUNT(*)
        FROM dbo.class_processing_item AS i WITH (UPDLOCK, HOLDLOCK)
        JOIN (VALUES (6, 5), (14, 6), (22, 7), (30, 8)) AS e(item_sn, job_sn)
          ON i.item_sn = e.item_sn AND i.job_sn = e.job_sn
        WHERE i.user_id = @studentId AND i.processing_state = 'NeedsReview'
          AND i.result_code = 'CROSS_DAY_WORK_REVIEW' AND i.attendance_sn IS NULL) <> 4
        THROW 51208, 'Student work items changed.', 1;

    IF EXISTS (
        SELECT 1 FROM dbo.class_processing_item AS i
        JOIN dbo.class_processing_job AS j ON j.job_sn = i.job_sn
        WHERE i.user_id = @studentId AND j.phase = 'B'
          AND j.class_start_at < '2026-12-16T19:45:00'
          AND i.item_sn <> 14 AND i.processing_state NOT IN ('Completed', 'Skipped'))
        THROW 51209, 'An earlier settlement is unresolved.', 1;

    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation WHERE attendance_sn = 4)
       OR EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log WHERE attendance_sn = 4)
        THROW 51210, 'Attendance 4 has reservation or usage records.', 1;

    IF NOT EXISTS (
        SELECT 1 FROM dbo.sdt_ticket_pass AS p WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.order_items AS o ON o.order_items_sn = p.order_items_sn
        WHERE p.pass_id = 'PASS20260602000038' AND p.owner_id = @studentId
          AND p.ticket_plan_kind_type = 'M_PASS' AND p.valid_status = 'Active'
          AND CONVERT(date, p.valid_sdate) <= '2026-12-16'
          AND CONVERT(date, p.valid_edate) >= '2026-12-16'
          AND o.order_items_payment_state = 'Paid'
          AND o.order_items_paid_at <= '2026-12-16T19:55:00')
        THROW 51211, 'Original monthly pass is no longer verifiable.', 1;

    IF EXISTS (SELECT 1 FROM dbo.sdt_presence_correction_log
               WHERE user_id = @studentId AND corrected_at >= '2026-12-16'
                 AND corrected_at < '2026-12-17')
        THROW 51212, 'Manual presence correction needs review.', 1;

    IF (SELECT COUNT(*) FROM dbo.device_record
        WHERE usr_id = @studentId AND attendance_sn = 4 AND outcome = 'Succeeded'
          AND affects_presence = 1 AND is_simulated = 0 AND identity_kind = 'Student'
          AND ((device_record_sn = 19 AND direction = 1 AND responded_at = '2026-12-16T19:52:19.333')
            OR (device_record_sn = 20 AND direction = 1 AND responded_at = '2026-12-16T19:52:30.594')
            OR (device_record_sn = 31 AND direction = 2 AND responded_at = '2026-12-16T20:02:17.007'))) <> 3
        THROW 51213, 'Gate evidence changed.', 1;

    IF EXISTS (SELECT 1 FROM dbo.device_record
               WHERE usr_id = @studentId AND is_simulated = 0 AND affects_presence = 1
                 AND outcome = 'Succeeded' AND responded_at >= '2026-12-16'
                 AND responded_at <= '2026-12-16T20:50:00'
                 AND device_record_sn NOT IN (19, 20, 31))
        THROW 51214, 'Additional successful gate evidence needs review.', 1;

    IF EXISTS (SELECT 1 FROM dbo.device_record
               WHERE usr_id = @studentId AND is_simulated = 0
                 AND COALESCE(requested_at, device_record_dt) >= '2026-12-16'
                 AND COALESCE(requested_at, device_record_dt) <= '2026-12-16T19:55:00'
                 AND (outcome IS NULL OR outcome IN ('Requested', 'Dispatched', 'Unknown')))
        THROW 51215, 'Unresolved gate outcome needs review.', 1;

    UPDATE dbo.sdt_att_record
       SET sdt_att_record_status = 'CheckOut',
           sdt_att_record_ticket_eligibility_state = 'Eligible',
           sdt_att_record_chk_in_time = '2026-12-16T19:52:30.594',
           sdt_att_record_check_in_evidence_source = 'Device',
           sdt_att_record_check_in_evidence_sn = 20,
           sdt_att_record_chk_out_time = '2026-12-16T20:02:17.007',
           sdt_att_record_remark = CONCAT(
               CASE WHEN NULLIF(sdt_att_record_remark, N'') IS NULL THEN N''
                    ELSE CONCAT(sdt_att_record_remark, N' | ') END,
               N'2026-12-16 跨日維運：依門禁 20（截止時進場）及 31（課後離場）確認月票出席；原 CROSS_DAY_WORK_REVIEW。'),
           sdt_att_record_upd_source = N'Maintenance_SQL',
           sdt_att_record_upd_by_staff = @operator,
           sdt_att_record_upd_date = @now
     WHERE sdt_att_record_sn = 4 AND user_id = @studentId
       AND sdt_att_record_status = 'Pending';
    IF @@ROWCOUNT <> 1 THROW 51216, 'Attendance update failed.', 1;

    UPDATE dbo.class_processing_item
       SET processing_state = CASE item_sn WHEN 6 THEN 'Skipped' WHEN 14 THEN 'Skipped' ELSE 'Completed' END,
           attendance_sn = CASE WHEN item_sn IN (22, 30) THEN 4 ELSE NULL END,
           result_code = CASE item_sn
               WHEN 6 THEN 'NOT_PRESENT_AT_CUTOFF'
               WHEN 14 THEN 'NO_CONFIRMED_ATTENDANCE'
               WHEN 22 THEN 'ATTENDANCE_CONFIRMED'
               ELSE 'MONTHLY_SETTLED' END,
           result_message = CASE item_sn
               WHEN 6 THEN N'跨日維運：瑜珈截止時無有效進場，不成立出席；原 CROSS_DAY_WORK_REVIEW。'
               WHEN 14 THEN N'跨日維運：瑜珈無確認出席，月票不結算；原 CROSS_DAY_WORK_REVIEW。'
               WHEN 22 THEN N'跨日維運：依門禁 20、31 與原月票確認皮拉提斯出席；原 CROSS_DAY_WORK_REVIEW。'
               ELSE N'跨日維運：皮拉提斯月票結算完成，不扣堂、不新增核銷；原 CROSS_DAY_WORK_REVIEW。' END,
           blocked_by_item_sn = NULL,
           next_attempt_at = NULL,
           completed_at = @now,
           updated_at = @now
     WHERE item_sn IN (6, 14, 22, 30) AND user_id = @studentId
       AND processing_state = 'NeedsReview' AND result_code = 'CROSS_DAY_WORK_REVIEW';
    IF @@ROWCOUNT <> 4 THROW 51217, 'Work item update failed.', 1;

    -- Jobs 5-8 retain NeedsReview because other students still require individual review.
    SELECT a.sdt_att_record_sn, a.sdt_att_record_status,
           a.sdt_att_record_ticket_eligibility_state, a.sdt_att_record_chk_in_time,
           a.sdt_att_record_check_in_evidence_source, a.sdt_att_record_check_in_evidence_sn,
           a.sdt_att_record_chk_out_time, i.job_sn, i.item_sn,
           i.processing_state, i.result_code, i.attendance_sn
    FROM dbo.sdt_att_record AS a
    JOIN dbo.class_processing_item AS i ON i.user_id = a.user_id AND i.item_sn IN (6, 14, 22, 30)
    WHERE a.sdt_att_record_sn = 4
    ORDER BY i.item_sn;

    IF @apply = 1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT @apply AS applied;
