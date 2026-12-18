-- One-time GymDBTest maintenance for seven remaining candidates in session 4, 2026-12-16.
-- Also resolves their session 3 A/B items because these precede Pilates settlement.
-- Default is validation/preview only; @apply=1 performs all changes atomically.
USE GymDBTest;
SET XACT_ABORT ON;
SET NOCOUNT ON;

DECLARE @apply bit = 0;
DECLARE @now datetime2(3) = CONVERT(datetime2(3), DATEADD(HOUR, 8, SYSUTCDATETIME()));
DECLARE @operator nvarchar(50) = LEFT(ORIGINAL_LOGIN(), 50);
DECLARE @lockResult int;
DECLARE @usageSn int;

DECLARE @students table
(
    user_id nvarchar(50) PRIMARY KEY,
    yoga_a bigint NOT NULL, yoga_b bigint NOT NULL,
    pilates_a bigint NOT NULL, pilates_b bigint NOT NULL,
    pilates_attendance int NULL
);
INSERT @students VALUES
('U0000000002',  5, 13, 21, 29, NULL),
('U0000000009',  7, 15, 23, 31, NULL),
('U0000000016',  8, 16, 24, 32, NULL),
('U0000000035',  9, 17, 25, 33, 5),
('U0000000074', 10, 18, 26, 34, 1),
('U0000000075', 11, 19, 27, 35, 2),
('U0000000076', 12, 20, 28, 36, 3);

DECLARE @expectedItems table
(
    item_sn bigint PRIMARY KEY, job_sn bigint NOT NULL, user_id nvarchar(50) NOT NULL,
    new_state varchar(20) NOT NULL, new_code varchar(60) NOT NULL,
    new_attendance_sn int NULL
);
INSERT @expectedItems
SELECT v.item_sn, v.job_sn, s.user_id,
       CASE WHEN v.job_sn IN (7,8) AND s.user_id IN ('U0000000035','U0000000076')
            THEN 'Completed' ELSE 'Skipped' END,
       CASE WHEN v.job_sn=5 THEN 'NOT_PRESENT_AT_CUTOFF'
            WHEN v.job_sn=6 THEN 'NO_CONFIRMED_ATTENDANCE'
            WHEN v.job_sn=7 AND s.user_id IN ('U0000000035','U0000000076') THEN 'ATTENDANCE_CONFIRMED'
            WHEN v.job_sn=7 THEN 'NOT_PRESENT_AT_CUTOFF'
            WHEN v.job_sn=8 AND s.user_id='U0000000035' THEN 'MONTHLY_SETTLED'
            WHEN v.job_sn=8 AND s.user_id='U0000000076' THEN 'CLASS_SETTLED'
            WHEN v.job_sn=8 AND s.pilates_attendance IS NOT NULL THEN 'NO_ELIGIBLE_ATTENDANCE'
            ELSE 'NO_CONFIRMED_ATTENDANCE' END,
       CASE WHEN v.job_sn IN (7,8) THEN s.pilates_attendance ELSE NULL END
FROM @students AS s
CROSS APPLY (VALUES (s.yoga_a,5),(s.yoga_b,6),(s.pilates_a,7),(s.pilates_b,8))
    AS v(item_sn,job_sn);

DECLARE @expectedGates table
(
    device_record_sn int PRIMARY KEY, user_id nvarchar(50) NOT NULL,
    direction int NOT NULL, requested_at datetime2(3) NOT NULL,
    responded_at datetime2(3) NOT NULL, attendance_sn int NULL
);
INSERT @expectedGates VALUES
(21,'U0000000035',1,'2026-12-16T19:53:43.710','2026-12-16T19:53:43.806',5),
(22,'U0000000035',1,'2026-12-16T19:54:45.403','2026-12-16T19:54:45.483',5),
(10,'U0000000074',1,'2026-12-16T19:46:05.513','2026-12-16T19:46:05.906',1),
(12,'U0000000074',2,'2026-12-16T19:46:25.027','2026-12-16T19:46:25.073',NULL),
(11,'U0000000075',1,'2026-12-16T19:46:16.810','2026-12-16T19:46:16.902',2),
(13,'U0000000075',2,'2026-12-16T19:46:43.253','2026-12-16T19:46:43.314',NULL),
(29,'U0000000075',2,'2026-12-16T19:59:26.037','2026-12-16T19:59:26.100',NULL),
(14,'U0000000076',2,'2026-12-16T19:48:11.687','2026-12-16T19:48:11.746',NULL),
(15,'U0000000076',2,'2026-12-16T19:49:54.097','2026-12-16T19:49:54.155',NULL),
(16,'U0000000076',1,'2026-12-16T19:50:08.533','2026-12-16T19:50:08.650',3),
(17,'U0000000076',1,'2026-12-16T19:50:17.907','2026-12-16T19:50:17.981',3),
(26,'U0000000076',2,'2026-12-16T19:56:56.967','2026-12-16T19:56:57.040',3);

BEGIN TRY
    BEGIN TRANSACTION;
    IF DB_NAME() <> N'GymDBTest' THROW 51300, 'Wrong database.', 1;
    IF @now <= '2026-12-16T20:50:00' THROW 51301, 'Return window has not ended.', 1;
    EXEC @lockResult = sys.sp_getapplock
        @Resource='gym:attendance-calendar', @LockMode='Exclusive',
        @LockOwner='Transaction', @LockTimeout=10000;
    IF @lockResult < 0 THROW 51302, 'Could not acquire attendance calendar lock.', 1;

    IF (SELECT COUNT(*) FROM dbo.cls_scdle_arnge WITH (UPDLOCK,HOLDLOCK)
        WHERE (cls_scdle_arnge_sn=3 AND cls_scdle_arnge_st='2026-12-16T18:40:00'
               AND cls_scdle_arnge_et='2026-12-16T19:35:00' AND cls_scdle_status='Open')
           OR (cls_scdle_arnge_sn=4 AND cls_scdle_arnge_st='2026-12-16T19:45:00'
               AND cls_scdle_arnge_et='2026-12-16T20:40:00' AND cls_scdle_status='Open')) <> 2
        THROW 51303, 'Schedule changed.', 1;
    IF (SELECT COUNT(*) FROM dbo.class_processing_job AS j WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.cls_scdle_arnge AS c ON c.cls_scdle_arnge_sn=j.cls_scdle_arnge_sn
        WHERE j.job_sn IN (5,6,7,8) AND j.processing_state='NeedsReview'
          AND j.class_start_at=c.cls_scdle_arnge_st AND j.class_end_at=c.cls_scdle_arnge_et
          AND ((j.job_sn IN (5,6) AND j.cls_scdle_arnge_sn=3)
            OR (j.job_sn IN (7,8) AND j.cls_scdle_arnge_sn=4))
          AND ((j.job_sn IN (5,7) AND j.phase='A')
            OR (j.job_sn IN (6,8) AND j.phase='B'))
          AND j.lease_token IS NULL AND j.lease_owner IS NULL AND j.lease_expires_at IS NULL) <> 4
        THROW 51304, 'Job changed or has a lease.', 1;
    IF (SELECT COUNT(*) FROM dbo.class_processing_item WITH (UPDLOCK,HOLDLOCK)
        WHERE job_sn IN (5,6,7,8)) <> 32
        THROW 51305, 'Unexpected class candidate count.', 1;
    IF (SELECT COUNT(*) FROM dbo.class_processing_item AS i WITH (UPDLOCK,HOLDLOCK)
        JOIN @expectedItems AS e ON e.item_sn=i.item_sn AND e.job_sn=i.job_sn AND e.user_id=i.user_id
        WHERE i.processing_state='NeedsReview' AND i.result_code='CROSS_DAY_WORK_REVIEW'
          AND i.attendance_sn IS NULL) <> 28
        THROW 51306, 'Target work items changed.', 1;
    IF (SELECT COUNT(*) FROM dbo.class_processing_item AS i WITH (UPDLOCK,HOLDLOCK)
        WHERE (i.item_sn=6 AND i.job_sn=5 AND i.processing_state='Skipped'
                AND i.result_code='NOT_PRESENT_AT_CUTOFF' AND i.attendance_sn IS NULL)
           OR (i.item_sn=14 AND i.job_sn=6 AND i.processing_state='Skipped'
                AND i.result_code='NO_CONFIRMED_ATTENDANCE' AND i.attendance_sn IS NULL)
           OR (i.item_sn=22 AND i.job_sn=7 AND i.processing_state='Completed'
                AND i.result_code='ATTENDANCE_CONFIRMED' AND i.attendance_sn=4)
           OR (i.item_sn=30 AND i.job_sn=8 AND i.processing_state='Completed'
                AND i.result_code='MONTHLY_SETTLED' AND i.attendance_sn=4)) <> 4
        THROW 51307, 'Previously resolved attendance 4 work changed.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.sdt_att_record WITH (UPDLOCK,HOLDLOCK)
        WHERE sdt_att_record_sn=4 AND cls_scdle_arnge_sn=4
          AND sdt_att_record_status='CheckOut'
          AND sdt_att_record_ticket_eligibility_state='Eligible'
          AND sdt_att_record_chk_in_time='2026-12-16T19:52:30.594'
          AND sdt_att_record_check_in_evidence_source='Device'
          AND sdt_att_record_check_in_evidence_sn=20
          AND sdt_att_record_chk_out_time='2026-12-16T20:02:17.007')
        THROW 51334, 'Previously resolved attendance 4 changed.', 1;

    IF (SELECT COUNT(*) FROM dbo.sdt_att_record AS a WITH (UPDLOCK,HOLDLOCK)
        JOIN @students AS s ON s.user_id=a.user_id
        JOIN dbo.cls_scdle_arnge AS c ON c.cls_scdle_arnge_sn=a.cls_scdle_arnge_sn
        WHERE c.cls_scdle_date='2026-12-16') <> 4
        THROW 51308, 'Same-day attendance set changed.', 1;
    IF (SELECT COUNT(*) FROM dbo.sdt_att_record AS a WITH (UPDLOCK,HOLDLOCK)
        JOIN @students AS s ON s.user_id=a.user_id AND s.pilates_attendance=a.sdt_att_record_sn
        WHERE a.cls_scdle_arnge_sn=4
          AND ((s.user_id='U0000000035' AND a.sdt_att_record_status='Pending'
                AND a.sdt_att_record_ticket_id='PASS20261127000139'
                AND a.sdt_att_record_ticket_eligibility_state IS NULL
                AND a.sdt_att_record_chk_in_time='2026-12-16T19:53:43.807'
                AND a.sdt_att_record_chk_out_time IS NULL
                AND a.sdt_att_record_check_in_evidence_source IS NULL
                AND a.sdt_att_record_check_in_evidence_sn IS NULL)
            OR (s.user_id='U0000000076' AND a.sdt_att_record_status='Pending'
                AND a.sdt_att_record_ticket_id='PASS20261216000150'
                AND a.sdt_att_record_ticket_eligibility_state IS NULL
                AND a.sdt_att_record_chk_in_time='2026-12-16T19:50:08.650'
                AND a.sdt_att_record_chk_out_time IS NULL
                AND a.sdt_att_record_check_in_evidence_source IS NULL
                AND a.sdt_att_record_check_in_evidence_sn IS NULL)
            OR (s.user_id='U0000000074' AND a.sdt_att_record_status='Cancelled'
                AND a.sdt_att_record_ticket_id='PASS20261216000148'
                AND a.sdt_att_record_ticket_eligibility_state IS NULL
                AND a.sdt_att_record_chk_in_time='2026-12-16T19:46:05.907'
                AND a.sdt_att_record_chk_out_time='2026-12-16T19:46:25.073')
            OR (s.user_id='U0000000075' AND a.sdt_att_record_status='Cancelled'
                AND a.sdt_att_record_ticket_id='PASS20261216000149'
                AND a.sdt_att_record_ticket_eligibility_state IS NULL
                AND a.sdt_att_record_chk_in_time='2026-12-16T19:46:16.900'
                AND a.sdt_att_record_chk_out_time='2026-12-16T19:46:43.313'))) <> 4
        THROW 51309, 'Attendance rows changed.', 1;

    IF (SELECT COUNT(*) FROM dbo.device_record AS d
        JOIN @expectedGates AS e ON e.device_record_sn=d.device_record_sn
          AND e.user_id=d.usr_id AND e.direction=d.direction
          AND e.requested_at=d.requested_at AND e.responded_at=d.responded_at
          AND (e.attendance_sn=d.attendance_sn OR (e.attendance_sn IS NULL AND d.attendance_sn IS NULL))
        WHERE d.identity_kind='Student' AND d.outcome='Succeeded'
          AND d.affects_presence=1 AND d.is_simulated=0) <> 12
        THROW 51310, 'Expected gate evidence changed.', 1;
    IF EXISTS (
        SELECT 1 FROM dbo.device_record AS d JOIN @students AS s ON s.user_id=d.usr_id
        LEFT JOIN @expectedGates AS e ON e.device_record_sn=d.device_record_sn
        WHERE d.is_simulated=0 AND d.outcome='Succeeded' AND d.affects_presence=1
          AND ((COALESCE(d.requested_at,d.device_record_dt)>='2026-12-16'
                AND COALESCE(d.requested_at,d.device_record_dt)<='2026-12-16T20:50:00')
            OR (d.responded_at>='2026-12-16' AND d.responded_at<='2026-12-16T20:50:00'))
          AND e.device_record_sn IS NULL)
        THROW 51311, 'Additional successful gate event needs review.', 1;
    IF EXISTS (
        SELECT 1 FROM dbo.device_record AS d JOIN @students AS s ON s.user_id=d.usr_id
        WHERE d.is_simulated=0
          AND COALESCE(d.requested_at,d.device_record_dt)>='2026-12-16'
          AND COALESCE(d.requested_at,d.device_record_dt)<='2026-12-16T20:50:00'
          AND (d.outcome IS NULL OR d.outcome IN ('Requested','Dispatched','Unknown')))
        THROW 51312, 'Unresolved gate event needs review.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.device_record
        WHERE device_record_sn=16 AND usr_id='U0000000076'
          AND request_id='03c9a7bf-5be3-4f92-8ef9-f344c578c7b0')
        THROW 51335, 'Pack reservation gate request changed.', 1;
    IF EXISTS (SELECT 1 FROM dbo.sdt_presence_correction_log AS c
               JOIN @students AS s ON s.user_id=c.user_id
               WHERE c.corrected_at>='2026-12-16' AND c.corrected_at<'2026-12-17')
        THROW 51313, 'Manual presence correction needs review.', 1;

    IF (SELECT COUNT(*) FROM dbo.sdt_profile WITH (UPDLOCK,HOLDLOCK)
        WHERE (usr_id='U0000000035' AND sdt_cur_ticket_id='PASS20261127000139'
               AND sdt_cur_ticket_type='M_PASS' AND sdt_cur_ticket_valid_state='Active')
           OR (usr_id='U0000000076' AND sdt_cur_ticket_id='PASS20261216000150'
               AND sdt_cur_ticket_type='PACK' AND sdt_cur_ticket_valid_state='Active'
               AND sdt_cur_ticket_remain_count=10)) <> 2
        THROW 51314, 'Student ticket projection changed.', 1;
    IF (SELECT COUNT(DISTINCT ur.usr_id) FROM dbo.user_role AS ur
        JOIN dbo.bmc_role AS br ON br.bmc_role_id=ur.bmc_role_id
        WHERE ur.usr_id IN ('U0000000035','U0000000076')
          AND ur.user_role_is_active=1 AND br.bmc_role_code='Student') <> 2
        THROW 51315, 'Student role missing.', 1;
    IF EXISTS (SELECT 1 FROM dbo.user_role AS ur
        JOIN dbo.bmc_role AS br ON br.bmc_role_id=ur.bmc_role_id
        WHERE ur.usr_id IN ('U0000000035','U0000000076')
          AND ur.user_role_is_active=1 AND br.bmc_role_code IN ('Admin','Staff','Instructor'))
        THROW 51316, 'Staff or instructor role needs review.', 1;
    IF (SELECT COUNT(*) FROM dbo.sdt_ticket_pass AS p WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.order_items AS o ON o.order_items_sn=p.order_items_sn
        WHERE o.order_items_payment_state='Paid' AND o.order_items_paid_at<='2026-12-16T19:55:00'
          AND p.valid_status='Active' AND p.valid_sdate<='2026-12-16T19:55:00'
          AND p.valid_edate>='2026-12-16T19:55:00'
          AND ((p.pass_sn=139 AND p.owner_id='U0000000035'
                AND p.pass_id='PASS20261127000139' AND p.ticket_plan_kind_type='M_PASS')
            OR (p.pass_sn=150 AND p.owner_id='U0000000076'
                AND p.pass_id='PASS20261216000150' AND p.ticket_plan_kind_type='PACK'
                AND p.credits_remaining=10))) <> 2
        THROW 51317, 'Original paid tickets changed.', 1;
    IF EXISTS (SELECT 1 FROM dbo.class_processing_item AS i
        JOIN dbo.class_processing_job AS j ON j.job_sn=i.job_sn
        WHERE i.user_id IN ('U0000000035','U0000000076')
          AND j.phase='B' AND j.class_start_at<'2026-12-16T19:45:00'
          AND j.job_sn<>6 AND i.processing_state NOT IN ('Completed','Skipped'))
        THROW 51318, 'Earlier settlement needs review.', 1;

    IF (SELECT COUNT(*) FROM dbo.sdt_ticket_credit_reservation WITH (UPDLOCK,HOLDLOCK)
        WHERE attendance_sn IN (1,2,3,5)) <> 2
        THROW 51319, 'Attendance reservations changed.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation WITH (UPDLOCK,HOLDLOCK)
        WHERE reservation_sn=1 AND attendance_sn=1 AND pass_sn=148
          AND reservation_state='Released' AND usage_sn IS NULL
          AND reason_code='EXIT_BEFORE_CUTOFF')
        THROW 51320, 'Earlier released reservation changed.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.sdt_ticket_credit_reservation WITH (UPDLOCK,HOLDLOCK)
        WHERE reservation_sn=2 AND attendance_sn=3 AND pass_sn=150
          AND reservation_state='Reserved' AND review_from_state IS NULL
          AND reserved_credits=1 AND usage_sn IS NULL
          AND source_type='GateRequest'
          AND source_key='03c9a7bf-5be3-4f92-8ef9-f344c578c7b0'
          AND created_at='2026-12-16T19:50:08.540'
          AND fixed_at IS NULL AND released_at IS NULL AND consumed_at IS NULL)
        THROW 51321, 'Pack reservation changed.', 1;
    IF (SELECT COUNT(*) FROM dbo.sdt_ticket_credit_reservation WITH (UPDLOCK,HOLDLOCK)
        WHERE pass_sn=150) <> 1
        THROW 51322, 'Pack has another reservation.', 1;
    IF EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log WITH (UPDLOCK,HOLDLOCK)
               WHERE attendance_sn IN (1,2,3,5)
                  OR pass_id='PASS20261216000150')
        THROW 51323, 'Existing usage needs review.', 1;

    IF @apply=0
    BEGIN
        SELECT 'PREVIEW_ONLY_NO_BUSINESS_WRITES' AS mode,
               7 AS students, 28 AS target_items,
               2 AS confirmed_pilates_attendances, 1 AS pack_credits_to_debit;
        SELECT e.user_id,e.job_sn,e.item_sn,e.new_state,e.new_code,e.new_attendance_sn
        FROM @expectedItems AS e ORDER BY e.user_id,e.job_sn;
    END
    ELSE
    BEGIN
        UPDATE dbo.sdt_att_record
        SET sdt_att_record_status='CheckIn', sdt_att_record_ticket_eligibility_state='Eligible',
            sdt_att_record_chk_in_time='2026-12-16T19:54:45.483',
            sdt_att_record_check_in_evidence_source='Device',
            sdt_att_record_check_in_evidence_sn=22,
            sdt_att_record_remark=CONCAT(
                CASE WHEN NULLIF(sdt_att_record_remark,N'') IS NULL THEN N''
                     ELSE CONCAT(sdt_att_record_remark,N' | ') END,
                N'2026-12-16 跨日維運：門禁 22 證實截止時在場，月票出席及結算；原 CROSS_DAY_WORK_REVIEW。'),
            sdt_att_record_upd_source=N'Maintenance_SQL',
            sdt_att_record_upd_by_staff=@operator, sdt_att_record_upd_date=@now
        WHERE sdt_att_record_sn=5 AND user_id='U0000000035'
          AND sdt_att_record_status='Pending';
        IF @@ROWCOUNT<>1 THROW 51324, 'Monthly attendance update failed.', 1;

        UPDATE dbo.sdt_att_record
        SET sdt_att_record_status='CheckOut', sdt_att_record_ticket_eligibility_state='Eligible',
            sdt_att_record_chk_in_time='2026-12-16T19:50:17.981',
            sdt_att_record_check_in_evidence_source='Device',
            sdt_att_record_check_in_evidence_sn=17,
            sdt_att_record_chk_out_time='2026-12-16T19:56:57.040',
            sdt_att_record_remark=CONCAT(
                CASE WHEN NULLIF(sdt_att_record_remark,N'') IS NULL THEN N''
                     ELSE CONCAT(sdt_att_record_remark,N' | ') END,
                N'2026-12-16 跨日維運：門禁 17、26 證實出席與離場，原堂數票固定並結算；原 CROSS_DAY_WORK_REVIEW。'),
            sdt_att_record_upd_source=N'Maintenance_SQL',
            sdt_att_record_upd_by_staff=@operator, sdt_att_record_upd_date=@now
        WHERE sdt_att_record_sn=3 AND user_id='U0000000076'
          AND sdt_att_record_status='Pending';
        IF @@ROWCOUNT<>1 THROW 51325, 'Pack attendance update failed.', 1;

        UPDATE dbo.sdt_ticket_credit_reservation
        SET reservation_state='Fixed', fixed_at=@now, updated_at=@now
        WHERE reservation_sn=2 AND attendance_sn=3 AND pass_sn=150
          AND reservation_state='Reserved' AND usage_sn IS NULL;
        IF @@ROWCOUNT<>1 THROW 51326, 'Pack reservation fix failed.', 1;

        UPDATE dbo.sdt_ticket_pass
        SET credits_remaining=credits_remaining-1, update_dt=@now, update_pn=@operator
        WHERE pass_sn=150 AND pass_id='PASS20261216000150'
          AND owner_id='U0000000076' AND valid_status='Active'
          AND credits_remaining=10;
        IF @@ROWCOUNT<>1 THROW 51327, 'Pack debit failed.', 1;

        DECLARE @insertedUsage table (usage_sn int PRIMARY KEY);
        INSERT dbo.sdt_ticket_usage_log
            (pass_id,usage_dt,usage_type,deducted_credits,rem_credits_snapshot,
             operator_id,remark,attendance_sn,usage_action,credits_before_snapshot,recorded_at)
        OUTPUT inserted.usage_sn INTO @insertedUsage
        VALUES ('PASS20261216000150','2026-12-16T20:40:00','Manual',1,9,
                @operator,N'2026-12-16 皮拉提斯跨日維運結算；原 CROSS_DAY_WORK_REVIEW。',
                3,'Consume',10,@now);
        SELECT @usageSn=usage_sn FROM @insertedUsage;
        IF @usageSn IS NULL THROW 51328, 'Pack usage insert failed.', 1;

        UPDATE dbo.sdt_ticket_credit_reservation
        SET reservation_state='Consumed', usage_sn=@usageSn, consumed_at=@now, updated_at=@now
        WHERE reservation_sn=2 AND attendance_sn=3 AND pass_sn=150
          AND reservation_state='Fixed' AND usage_sn IS NULL;
        IF @@ROWCOUNT<>1 THROW 51329, 'Pack reservation consume failed.', 1;

        UPDATE dbo.sdt_profile
        SET sdt_cur_ticket_remain_count=9, sdt_cur_ticket_up_dt=@now
        WHERE usr_id='U0000000076' AND sdt_cur_ticket_id='PASS20261216000150'
          AND sdt_cur_ticket_remain_count=10;
        IF @@ROWCOUNT<>1 THROW 51330, 'Pack profile projection update failed.', 1;

        UPDATE i
        SET processing_state=e.new_state, attendance_sn=e.new_attendance_sn,
            result_code=e.new_code,
            result_message=CASE
                WHEN e.job_sn=5 THEN N'跨日維運：瑜珈截止時不在場，原 CROSS_DAY_WORK_REVIEW。'
                WHEN e.job_sn=6 THEN N'跨日維運：瑜珈無確認出席，不結算；原 CROSS_DAY_WORK_REVIEW。'
                WHEN e.job_sn=7 AND e.new_state='Completed' THEN N'跨日維運：依原門禁與票券確認皮拉提斯出席；原 CROSS_DAY_WORK_REVIEW。'
                WHEN e.job_sn=7 THEN N'跨日維運：皮拉提斯截止時不在場，原 CROSS_DAY_WORK_REVIEW。'
                WHEN e.job_sn=8 AND e.new_code='MONTHLY_SETTLED' THEN N'跨日維運：有效月票完成結算，不扣堂；原 CROSS_DAY_WORK_REVIEW。'
                WHEN e.job_sn=8 AND e.new_code='CLASS_SETTLED' THEN N'跨日維運：原堂數票扣一堂，核銷與占用一致；原 CROSS_DAY_WORK_REVIEW。'
                ELSE N'跨日維運：未確認符合資格的皮拉提斯出席，不扣堂；原 CROSS_DAY_WORK_REVIEW。' END,
            blocked_by_item_sn=NULL, next_attempt_at=NULL,
            completed_at=@now, updated_at=@now
        FROM dbo.class_processing_item AS i
        JOIN @expectedItems AS e ON e.item_sn=i.item_sn AND e.job_sn=i.job_sn AND e.user_id=i.user_id
        WHERE i.processing_state='NeedsReview' AND i.result_code='CROSS_DAY_WORK_REVIEW';
        IF @@ROWCOUNT<>28 THROW 51331, 'Work item update failed.', 1;

        IF EXISTS (SELECT 1 FROM dbo.class_processing_item
                   WHERE job_sn IN (5,6,7,8) AND processing_state NOT IN ('Completed','Skipped'))
            THROW 51332, 'Other work items still need review.', 1;
        UPDATE dbo.class_processing_job
        SET processing_state='Completed', completed_at=@now,
            next_attempt_at=NULL, updated_at=@now
        WHERE job_sn IN (5,6,7,8) AND processing_state='NeedsReview';
        IF @@ROWCOUNT<>4 THROW 51333, 'Job completion failed.', 1;

        SELECT i.user_id,i.job_sn,i.item_sn,i.processing_state,i.result_code,i.attendance_sn
        FROM dbo.class_processing_item AS i
        JOIN @expectedItems AS e ON e.item_sn=i.item_sn
        ORDER BY i.user_id,i.job_sn;
        SELECT sdt_att_record_sn,user_id,sdt_att_record_status,
               sdt_att_record_ticket_eligibility_state,sdt_att_record_chk_in_time,
               sdt_att_record_check_in_evidence_source,sdt_att_record_check_in_evidence_sn,
               sdt_att_record_chk_out_time
        FROM dbo.sdt_att_record WHERE sdt_att_record_sn IN (1,2,3,5)
        ORDER BY sdt_att_record_sn;
        SELECT p.pass_id,p.credits_remaining,r.reservation_state,r.fixed_at,
               r.consumed_at,r.usage_sn
        FROM dbo.sdt_ticket_pass AS p
        JOIN dbo.sdt_ticket_credit_reservation AS r ON r.pass_sn=p.pass_sn
        WHERE p.pass_sn=150 AND r.reservation_sn=2;
        SELECT job_sn,cls_scdle_arnge_sn,phase,processing_state,completed_at
        FROM dbo.class_processing_job WHERE job_sn IN (5,6,7,8)
        ORDER BY job_sn;
        SELECT u.usage_sn,u.attendance_sn,u.pass_id,u.usage_action,
               u.deducted_credits,u.credits_before_snapshot,u.rem_credits_snapshot,
               u.usage_dt,u.recorded_at,p.sdt_cur_ticket_remain_count
        FROM dbo.sdt_ticket_usage_log AS u
        JOIN dbo.sdt_profile AS p ON p.usr_id='U0000000076'
        WHERE u.usage_sn=@usageSn;
    END;

    IF @apply=1 COMMIT TRANSACTION;
    ELSE ROLLBACK TRANSACTION;
    SELECT @apply AS applied, @usageSn AS new_usage_sn;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
