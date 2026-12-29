-- Read only. Set one usage key and Reverse or Consume (Reinstate).
DECLARE @target int = NULL, @action varchar(20) = 'Reverse';
DECLARE @now datetime2(3)=CONVERT(datetime2(3),SYSUTCDATETIME() AT TIME ZONE 'UTC' AT TIME ZONE 'Taipei Standard Time');
;WITH evidence AS (
 SELECT x.target_usage_sn, u.attendance_sn, a.cls_scdle_arnge_sn session_sn, a.user_id,
        a.sdt_att_record_status attendance_status, a.sdt_att_record_ticket_eligibility_state eligibility,
        a.sdt_att_record_chk_in_time check_in, a.sdt_att_record_ticket_id attendance_pass,
        c.cls_scdle_arnge_st start_at, c.cls_scdle_arnge_et end_at, c.cls_scdle_status session_status,
        u.pass_id, p.pass_sn, p.owner_id, s.usr_id, s.sdt_cur_ticket_id current_pass,
        s.sdt_cur_ticket_remain_count summary_balance, p.orders_sn, p.order_items_sn,
        o.orders_buyer_id buyer_id, o.orders_sn header_key, i.order_items_sn item_key, i.orders_sn item_order,
        o.orders_overall_payment_state header_state, i.order_items_payment_state item_state,
        i.order_items_paid_at paid_at, p.ticket_plan_kind_type kind, p.ticket_plan_kind_code plan_code,
        p.valid_status, p.valid_sdate, p.valid_edate, p.ended_at, p.renewed_from_pass_sn,
        p.credits_total, p.credits_remaining, p.credits_remaining expected_before,
        CASE @action WHEN 'Reverse' THEN -1 WHEN 'Consume' THEN 1 END deducted,
        (SELECT COUNT(*) FROM dbo.sdt_ticket_pass WHERE pass_id=u.pass_id) pass_matches,
        (SELECT COUNT(*) FROM dbo.orders oh JOIN dbo.order_items di ON di.orders_sn=oh.orders_sn
         WHERE oh.orders_sn=p.orders_sn AND di.order_items_sn=p.order_items_sn) key_matches,
        (SELECT COUNT(*) FROM dbo.sdt_ticket_pass WHERE owner_id=p.owner_id AND valid_status='Active' AND pass_sn<>p.pass_sn) other_active,
        (SELECT COUNT(*) FROM dbo.sdt_ticket_pass WHERE renewed_from_pass_sn=p.pass_sn
          AND valid_status NOT IN ('UnActive','Cancelled')) successors,
        settlement.items, settlement.completed, h.original_sn, h.reverse_sn, h.restored_sn,
        h.history_count, h.invalid_rows, h.last_sn, u.usage_action, r.live_count, r.consumed_links,
        CASE WHEN p.pass_sn IS NOT NULL THEN holds.held END protected_credits, holds.needs_review
 FROM (VALUES(@target)) x(target_usage_sn)
 LEFT JOIN dbo.sdt_ticket_usage_log u ON u.usage_sn=x.target_usage_sn
 LEFT JOIN dbo.sdt_att_record a ON a.sdt_att_record_sn=u.attendance_sn
 LEFT JOIN dbo.cls_scdle_arnge c ON c.cls_scdle_arnge_sn=a.cls_scdle_arnge_sn
 LEFT JOIN dbo.sdt_profile s ON s.usr_id=a.user_id
 OUTER APPLY (SELECT TOP (1) * FROM dbo.sdt_ticket_pass WHERE pass_id=u.pass_id ORDER BY pass_sn) p
 LEFT JOIN dbo.orders o ON o.orders_sn=p.orders_sn
 LEFT JOIN dbo.order_items i ON i.order_items_sn=p.order_items_sn
 OUTER APPLY (
    SELECT COUNT(*) items, COUNT(CASE WHEN b.processing_state='Completed' THEN 1 END) completed
    FROM dbo.class_processing_item b JOIN dbo.class_processing_job j ON j.job_sn=b.job_sn
    WHERE j.phase='B' AND j.cls_scdle_arnge_sn=a.cls_scdle_arnge_sn
      AND b.user_id=a.user_id AND b.attendance_sn=u.attendance_sn
 ) settlement
 OUTER APPLY (
    SELECT MIN(v.usage_sn) original_sn, MAX(v.usage_sn) last_sn, COUNT(*) history_count,
      MAX(CASE WHEN v.usage_action='Reverse' THEN v.usage_sn END) reverse_sn,
      MAX(CASE WHEN v.reinstates_reverse_sn IS NOT NULL THEN v.usage_sn END) restored_sn,
      SUM(v.invalid_row) invalid_rows
    FROM (SELECT w.*, CASE WHEN w.pass_id=u.pass_id AND w.recorded_at IS NOT NULL AND w.usage_dt=c.cls_scdle_arnge_et
        AND w.credits_before_snapshot BETWEEN 0 AND p.credits_total AND w.rem_credits_snapshot BETWEEN 0 AND p.credits_total
        AND CONVERT(bigint,w.credits_before_snapshot)-w.deducted_credits=w.rem_credits_snapshot
        AND ((w.prev_sn IS NULL AND w.usage_action='Consume' AND w.usage_type IN ('Manual','Auto_Settlement')
           AND w.deducted_credits=1 AND w.reversed_usage_sn IS NULL AND w.reinstates_reverse_sn IS NULL)
         OR (w.prev_action='Consume' AND w.usage_type='Manual' AND w.usage_action='Reverse' AND w.deducted_credits=-1
           AND w.reversed_usage_sn=w.prev_sn AND w.reinstates_reverse_sn IS NULL)
         OR (w.prev_action='Reverse' AND w.usage_type='Manual' AND w.usage_action='Consume' AND w.deducted_credits=1
           AND w.reinstates_reverse_sn=w.prev_sn AND w.reversed_usage_sn IS NULL))
        THEN 0 ELSE 1 END invalid_row
      FROM (SELECT l.*, LAG(usage_sn) OVER(ORDER BY usage_sn) prev_sn,
                 LAG(usage_action) OVER(ORDER BY usage_sn) prev_action
          FROM dbo.sdt_ticket_usage_log l WHERE l.attendance_sn=u.attendance_sn) w) v
 ) h
 OUTER APPLY (
    SELECT COUNT(*) live_count, SUM(q.linked) consumed_links
    FROM (SELECT CASE WHEN reservation_state='Consumed' AND pass_sn=p.pass_sn AND usage_sn=h.original_sn
           THEN 1 ELSE 0 END linked
          FROM dbo.sdt_ticket_credit_reservation WHERE attendance_sn=u.attendance_sn
          AND reservation_state IN ('Consumed','Reserved','Fixed','NeedsReview')) q
 ) r
 OUTER APPLY (
    SELECT COALESCE(SUM(CASE WHEN reservation_state IN ('Reserved','Fixed') THEN CONVERT(bigint,reserved_credits) END),0) held,
           COUNT(CASE WHEN reservation_state='NeedsReview' THEN 1 END) needs_review
    FROM dbo.sdt_ticket_credit_reservation WHERE pass_sn=p.pass_sn
 ) holds
), balances AS (
 SELECT *, CONVERT(bigint,expected_before)-deducted expected_after FROM evidence
), decision AS (
 SELECT *, CASE
  WHEN deducted IS NULL THEN 'InvalidAction'
  WHEN usage_action IS NULL THEN 'MissingUsage'
  WHEN usr_id IS NULL OR start_at IS NULL OR end_at IS NULL OR pass_sn IS NULL THEN 'MissingRelation'
  WHEN pass_matches<>1 OR attendance_pass IS NULL OR attendance_pass<>pass_id THEN 'WrongPass'
  WHEN header_key IS NULL THEN 'MissingOrder'
  WHEN item_key IS NULL THEN 'MissingItem'
  WHEN key_matches<>1 THEN 'KeyMismatch'
  WHEN buyer_id IS NULL OR owner_id IS NULL OR buyer_id<>owner_id OR owner_id<>user_id THEN 'OwnerMismatch'
  WHEN CASE WHEN header_state='Paid' AND item_state='Paid' AND paid_at IS NOT NULL THEN 1
            WHEN header_state='UnPaid' AND item_state='UnPaid' AND paid_at IS NULL THEN 1 ELSE 0 END=0 THEN 'PaymentMismatch'
  WHEN valid_status='Depleted' OR credits_remaining<=0 THEN 'Depleted'
  WHEN valid_status='Expire' OR (plan_code<>'SINGLE' AND valid_edate<CONVERT(date,@now)) THEN 'Expired'
  WHEN successors>0 OR current_pass IS NULL OR current_pass<>pass_id THEN 'SuccessorOrNotCurrent'
  WHEN other_active>0 THEN 'MultipleActive'
  WHEN CASE WHEN kind='PACK' AND valid_status='Active' AND ended_at IS NULL
       AND (plan_code='SINGLE' OR CONVERT(date,@now) BETWEEN valid_sdate AND valid_edate) THEN 1 ELSE 0 END=0 THEN 'InvalidPass'
  WHEN CASE WHEN attendance_status IN ('CheckIn','CheckOut') AND eligibility='Eligible' AND check_in IS NOT NULL
       AND session_status<>'Cancel' AND end_at<=@now AND start_at<end_at THEN 1 ELSE 0 END=0 THEN 'InvalidAttendance'
  WHEN items<>1 OR completed<>1 THEN 'IncompleteSettlement'
  WHEN invalid_rows<>0 OR EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log z JOIN dbo.sdt_ticket_usage_log v
     ON v.usage_sn IN (z.reversed_usage_sn,z.reinstates_reverse_sn)
     WHERE v.attendance_sn=balances.attendance_sn AND (z.attendance_sn IS NULL OR z.attendance_sn<>v.attendance_sn)) THEN 'InvalidHistory'
  WHEN last_sn<>@target OR history_count>2 OR usage_action=@action THEN 'RepeatedOrWrongAction'
  WHEN needs_review>0 THEN 'NeedsReview'
  WHEN live_count<>1 OR consumed_links<>1 THEN 'ReservationConflict'
  WHEN expected_before BETWEEN 1 AND credits_total AND expected_after BETWEEN 1 AND credits_total
       AND expected_before>=protected_credits AND expected_after>=protected_credits
       AND summary_balance=expected_before THEN 'Eligible'
  ELSE 'BalanceConflict' END reason_code
 FROM balances
)
SELECT DB_NAME() database_name,@now diagnosed_at,@action requested_action,
       CONVERT(bit,CASE WHEN reason_code='Eligible' THEN 1 ELSE 0 END) eligible,
       CASE WHEN reason_code='Eligible' THEN N'僅供診斷，套用前需重新預覽'
            WHEN reason_code IN ('NeedsReview','ReservationConflict','BalanceConflict') THEN N'人工核對占用、摘要及更正前後餘額'
            WHEN reason_code IN ('InvalidHistory','RepeatedOrWrongAction') THEN N'核對原扣、沖銷與恢復鏈，禁止重送'
            ELSE N'依拒絕代碼核對訂單雙鍵、歸屬、票況及出席結算證據' END review_note,
       * FROM decision;
