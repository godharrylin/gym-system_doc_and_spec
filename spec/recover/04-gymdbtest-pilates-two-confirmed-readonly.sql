-- GymDBTest / 2026-12-16 / follow-up evidence for students 35 and 76.
-- Read-only queries. No business data is changed.
USE GymDBTest;
SET NOCOUNT ON;

SELECT i.user_id, j.job_sn, j.cls_scdle_arnge_sn, j.phase,
       j.class_start_at, j.processing_state AS job_state,
       i.item_sn, i.processing_state AS item_state,
       i.result_code, i.attendance_sn
FROM dbo.class_processing_item AS i
JOIN dbo.class_processing_job AS j ON j.job_sn = i.job_sn
WHERE i.user_id IN ('U0000000035', 'U0000000076')
ORDER BY i.user_id, j.class_start_at, j.phase;

SELECT p.owner_id, p.pass_sn, p.pass_id, p.ticket_plan_kind_type,
       p.valid_status, p.credits_remaining,
       p.valid_sdate, p.valid_edate, p.ended_at, p.end_reason,
       o.order_items_payment_state, o.order_items_paid_at
FROM dbo.sdt_ticket_pass AS p
JOIN dbo.order_items AS o ON o.order_items_sn = p.order_items_sn
WHERE p.pass_id IN ('PASS20261127000139', 'PASS20261216000150');

SELECT usr_id, sdt_cur_ticket_id, sdt_cur_ticket_type,
       sdt_cur_ticket_valid_state, sdt_cur_ticket_remain_count
FROM dbo.sdt_profile
WHERE usr_id IN ('U0000000035', 'U0000000076');

SELECT ur.usr_id, br.bmc_role_code, ur.user_role_is_active
FROM dbo.user_role AS ur
JOIN dbo.bmc_role AS br ON br.bmc_role_id = ur.bmc_role_id
WHERE ur.usr_id IN ('U0000000035', 'U0000000076')
ORDER BY ur.usr_id, br.bmc_role_code;

SELECT r.reservation_sn, r.attendance_sn, r.pass_sn,
       r.reservation_state, r.review_from_state,
       r.reserved_credits, r.usage_sn,
       r.source_type, r.source_key, r.created_at, r.fixed_at,
       r.released_at, r.consumed_at
FROM dbo.sdt_ticket_credit_reservation AS r
WHERE r.pass_sn = 150
ORDER BY r.reservation_sn;

SELECT u.usage_sn, u.attendance_sn, u.pass_id, u.usage_action,
       u.usage_type, u.deducted_credits, u.credits_before_snapshot,
       u.rem_credits_snapshot, u.usage_dt, u.recorded_at
FROM dbo.sdt_ticket_usage_log AS u
WHERE u.pass_id = 'PASS20261216000150'
ORDER BY u.usage_sn;

SELECT c.cls_scdle_arnge_sn, c.class_name, c.cls_scdle_arnge_st,
       c.cls_scdle_arnge_et, c.cls_scdle_status,
       j.job_sn, j.phase, j.processing_state,
       j.class_start_at, j.class_end_at
FROM dbo.cls_scdle_arnge AS c
JOIN dbo.class_processing_job AS j
  ON j.cls_scdle_arnge_sn = c.cls_scdle_arnge_sn
WHERE c.cls_scdle_arnge_sn IN (3, 4)
ORDER BY c.cls_scdle_arnge_sn, j.phase;
