-- GymDBTest / 2026-12-16 / session 4 / jobs 7 and 8.
-- Read-only evidence collection for the seven candidates other than attendance 4's student.
-- No attendance, ticket, job, or item rows are changed.
USE GymDBTest;
SET NOCOUNT ON;

DROP TABLE IF EXISTS #target;
SELECT DISTINCT i.user_id
INTO #target
FROM dbo.class_processing_item AS i
WHERE i.job_sn IN (7, 8)
  AND i.user_id <> (
      SELECT user_id FROM dbo.class_processing_item
      WHERE item_sn = 22 AND job_sn = 7
  );

SELECT (SELECT COUNT(*) FROM #target) AS target_students;

SELECT i.user_id, j.cls_scdle_arnge_sn, j.job_sn, j.phase,
       j.processing_state AS job_state,
       i.item_sn, i.processing_state AS item_state,
       i.result_code, i.attendance_sn, i.blocked_by_item_sn,
       i.processing_attempts
FROM dbo.class_processing_item AS i
JOIN dbo.class_processing_job AS j ON j.job_sn = i.job_sn
JOIN #target AS t ON t.user_id = i.user_id
WHERE j.job_sn IN (5, 6, 7, 8)
ORDER BY i.user_id, j.job_sn;

SELECT a.user_id, a.sdt_att_record_sn AS attendance_sn,
       a.cls_scdle_arnge_sn, a.sdt_att_record_status AS attendance_state,
       a.sdt_att_record_ticket_id AS pass_id,
       a.sdt_att_record_ticket_eligibility_state AS eligibility,
       a.sdt_att_record_chk_in_time AS check_in_at,
       a.sdt_att_record_check_in_evidence_source AS evidence_source,
       a.sdt_att_record_check_in_evidence_sn AS evidence_sn,
       a.sdt_att_record_chk_out_time AS check_out_at
FROM dbo.sdt_att_record AS a
JOIN #target AS t ON t.user_id = a.user_id
JOIN dbo.cls_scdle_arnge AS c
  ON c.cls_scdle_arnge_sn = a.cls_scdle_arnge_sn
WHERE c.cls_scdle_date = '2026-12-16'
ORDER BY a.user_id, c.cls_scdle_arnge_st;

SELECT d.usr_id AS user_id, d.device_record_sn, d.direction,
       d.identity_kind, d.outcome, d.affects_presence, d.is_simulated,
       d.requested_at, d.responded_at, d.attendance_sn, d.result_code
FROM dbo.device_record AS d
JOIN #target AS t ON t.user_id = d.usr_id
WHERE COALESCE(d.requested_at, d.device_record_dt) >= '2026-12-16'
  AND COALESCE(d.requested_at, d.device_record_dt) < '2026-12-17'
ORDER BY d.usr_id, COALESCE(d.requested_at, d.device_record_dt),
         d.device_record_sn;

SELECT c.*
FROM dbo.sdt_presence_correction_log AS c
JOIN #target AS t ON t.user_id = c.user_id
WHERE c.corrected_at >= '2026-12-16'
  AND c.corrected_at < '2026-12-17'
ORDER BY c.user_id, c.corrected_at;

SELECT a.user_id, a.sdt_att_record_sn AS attendance_sn,
       p.pass_id, p.ticket_plan_kind_type, p.valid_status,
       p.valid_sdate, p.valid_edate, p.credits_remaining,
       o.order_items_payment_state, o.order_items_paid_at
FROM dbo.sdt_att_record AS a
JOIN #target AS t ON t.user_id = a.user_id
JOIN dbo.sdt_ticket_pass AS p
  ON p.pass_id = a.sdt_att_record_ticket_id
JOIN dbo.order_items AS o ON o.order_items_sn = p.order_items_sn
ORDER BY a.user_id, a.sdt_att_record_sn;

SELECT a.user_id, r.attendance_sn, r.reservation_sn, r.pass_sn,
       r.reservation_state, r.review_from_state, r.reserved_credits,
       r.usage_sn, r.reason_code
FROM dbo.sdt_ticket_credit_reservation AS r
JOIN dbo.sdt_att_record AS a ON a.sdt_att_record_sn = r.attendance_sn
JOIN #target AS t ON t.user_id = a.user_id
ORDER BY a.user_id, r.attendance_sn, r.reservation_sn;

SELECT a.user_id, u.attendance_sn, u.usage_sn, u.pass_id,
       u.usage_action, u.usage_type, u.deducted_credits,
       u.credits_before_snapshot, u.rem_credits_snapshot,
       u.usage_dt, u.recorded_at, u.reversed_usage_sn
FROM dbo.sdt_ticket_usage_log AS u
JOIN dbo.sdt_att_record AS a ON a.sdt_att_record_sn = u.attendance_sn
JOIN #target AS t ON t.user_id = a.user_id
ORDER BY a.user_id, u.attendance_sn, u.usage_sn;
