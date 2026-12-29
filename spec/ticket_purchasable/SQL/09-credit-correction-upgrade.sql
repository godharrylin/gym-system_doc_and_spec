-- Phase 09 upgrade. Maintenance connection only. Stop operators and reconcile pending previews first.
-- DOC 4d5d4901. SHA-256 over UTF-16LE, LF, canonical ALTER header for gym_credit_correct.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
DECLARE @PreviewOnly bit = 1;
IF DB_NAME()<>'GymDB' OR @@TRANCOUNT<>0 OR (@@OPTIONS & 2)<>0
 THROW 51100,'Expected GymDB, autocommit and dedicated connection.',1;
DECLARE @old binary(32)=0xFDAD79362C111340455E483583CBA1B33CED7AD67A15033AB1C3293FBADBC963,
        @new binary(32)=0x14AC172062EB6703B03825381D13E4039B2EF9932710B0C2F28FC3C464B78FA0,
        @lookup binary(32)=0x46BFEAA1CDAE260D10C281B1778F24E9D20CC9333BDDD0962E9F5BD1797DD007;
DECLARE @desired binary(32)=@new, @current binary(32), @definition nvarchar(max),
        @id int=OBJECT_ID('dbo.gym_credit_correct','P'), @lock int, @changed bit=0;
BEGIN TRY
 BEGIN TRANSACTION;
 EXEC @lock=sys.sp_getapplock @Resource='gym:attendance-calendar',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=5000;
 IF @lock<0 THROW 51101,'Attendance busy.',1;
 IF @id IS NULL OR OBJECT_ID('dbo.gym_credit_lookup','P') IS NULL
    OR OBJECT_ID('dbo.credit_correction_operation','U') IS NULL
    OR COL_LENGTH('dbo.credit_correction_operation','snapshot_hash')<>32
    OR COL_LENGTH('dbo.sdt_ticket_usage_log','reinstates_reverse_sn') IS NULL
    OR COL_LENGTH('dbo.sdt_ticket_usage_log','reversed_usage_sn') IS NULL
    OR (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.credit_correction_operation')
      AND name IN ('operation_id','target_sn','action','reason','operator_login','created_at','expected_before',
                   'expected_after','snapshot_hash','result_sn','completed_at'))<>11
    OR (SELECT COUNT(*) FROM sys.indexes WHERE is_unique=1 AND is_disabled=0 AND is_hypothetical=0
        AND ((object_id=OBJECT_ID('dbo.sdt_ticket_usage_log') AND name IN
        ('UX_usage_initial_consume','UX_usage_reverse_once','UX_usage_reinstate_once'))
        OR (object_id=OBJECT_ID('dbo.credit_correction_operation') AND name='UX_credit_correction_result')))<>4
    THROW 51102,'Missing correction prerequisites.',1;
 WHILE 1=1
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM sys.database_principals WHERE name='gym_credit_operator' AND type='R')
    OR (SELECT COUNT(*) FROM sys.database_permissions WHERE class=1 AND minor_id=0 AND permission_name='EXECUTE'
      AND state IN ('G','W') AND grantee_principal_id=DATABASE_PRINCIPAL_ID('gym_credit_operator')
      AND major_id IN (@id,OBJECT_ID('dbo.gym_credit_lookup')))<>2
    THROW 51103,'Check both operator grants.',1;
  SET @definition=REPLACE(OBJECT_DEFINITION(OBJECT_ID('dbo.gym_credit_lookup')),CHAR(13),'');
  IF @definition IS NULL OR HASHBYTES('SHA2_256',TRIM(CHAR(10)+' ' FROM @definition))<>@lookup
    THROW 51104,'Unknown lookup version.',1;
  SET @definition=TRIM(CHAR(10)+' ' FROM REPLACE(OBJECT_DEFINITION(@id),CHAR(13),''));
  IF LEFT(@definition,7)='CREATE ' SET @definition=STUFF(@definition,1,6,'ALTER');
  SET @current=HASHBYTES('SHA2_256',@definition);
  IF @current IS NULL OR @current NOT IN (@old,@new) THROW 51105,'Unknown correction version.',1;
  IF @changed=1 AND @current<>@desired THROW 51106,'Version verification failed.',1;
  IF @current=@desired OR @PreviewOnly=1 BREAK;
  EXEC sys.sp_executesql N'ALTER PROCEDURE dbo.gym_credit_correct @mode varchar(8), @operation uniqueidentifier,
 @target int=NULL,@action varchar(7)=NULL,@reason nvarchar(500)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @login sysname=ORIGINAL_LOGIN(),@now datetime2(3)=CONVERT(datetime2(3),SYSUTCDATETIME() AT TIME ZONE ''UTC'' AT TIME ZONE ''Taipei Standard Time'');
 IF @mode NOT IN (''Preview'',''Apply'',''Result'') OR @mode IS NULL OR @operation IS NULL THROW 51003,''Invalid mode or operation.'',1;
 IF @mode<>''Result'' AND @@TRANCOUNT<>0 THROW 51018,''Use a dedicated transaction.'',1;
 IF @mode<>''Result''
 BEGIN TRY
 BEGIN TRANSACTION;
 DECLARE @lock int;
 EXEC @lock=sys.sp_getapplock @Resource=''gym:attendance-calendar'',@LockMode=''Exclusive'',@LockOwner=''Transaction'',@LockTimeout=5000;
 IF @lock<0 THROW 51004,''Attendance is busy.'',1;
 DECLARE @stored binary(32),@result int,@actor sysname;
 IF @mode=''Apply''
 BEGIN
  SELECT @actor=operator_login,@target=target_sn,@action=action,@reason=reason,@stored=snapshot_hash,@result=result_sn
  FROM dbo.credit_correction_operation WITH(UPDLOCK,HOLDLOCK) WHERE operation_id=@operation;
  IF @actor IS NULL OR @actor<>@login THROW 51005,''Preview not found for this login.'',1;
 END
 ELSE IF EXISTS(SELECT 1 FROM dbo.credit_correction_operation WHERE operation_id=@operation)
  THROW 51006,''Operation already exists. Use Result.'',1;
 IF @result IS NULL
 BEGIN
  IF @action IS NULL OR @action NOT IN (''Consume'',''Reverse'') OR NULLIF(TRIM(@reason),'''') IS NULL OR LEN(@login)>50
   THROW 51007,''Invalid action, reason, or login length.'',1;
  DECLARE @att int,@pass nvarchar(50),@student nvarchar(50),@sn int,@end datetime2(3),@session int,
   @before int,@total int,@held bigint,@after int,@original int,@fingerprint binary(32),@state nvarchar(max);
  DECLARE @ownerId varchar(50), @order int, @item int, @locked int, @code varchar(40);
  SELECT @ownerId=a.user_id,@order=p.orders_sn,@item=p.order_items_sn
  FROM dbo.sdt_ticket_usage_log u JOIN dbo.sdt_att_record a ON a.sdt_att_record_sn=u.attendance_sn
  JOIN dbo.sdt_ticket_pass p ON p.pass_id=u.pass_id WHERE u.usage_sn=@target;
  IF @@ROWCOUNT<>1 THROW 51008,''Missing or ambiguous target.'',1;

  SELECT @student=usr_id FROM dbo.sdt_profile WITH(UPDLOCK,HOLDLOCK) WHERE usr_id=@ownerId;
  IF @@ROWCOUNT<>1 THROW 51008,''Owner changed.'',1;
  SELECT @locked=orders_sn FROM dbo.orders WITH(UPDLOCK,HOLDLOCK) WHERE orders_sn=@order AND orders_buyer_id=@ownerId;
  IF @@ROWCOUNT<>1 THROW 51008,''Order or buyer changed.'',1;
  SELECT @locked=order_items_sn FROM dbo.order_items WITH(UPDLOCK,HOLDLOCK)
   WHERE orders_sn=@order ORDER BY order_items_sn ASC;
  SELECT @locked=pass_sn FROM dbo.sdt_ticket_pass WITH(UPDLOCK,HOLDLOCK)
   WHERE owner_id=@ownerId ORDER BY pass_sn ASC;
  IF NOT EXISTS(SELECT 1 FROM dbo.sdt_ticket_usage_log u JOIN dbo.sdt_att_record a ON a.sdt_att_record_sn=u.attendance_sn
    JOIN dbo.sdt_ticket_pass p ON p.pass_id=u.pass_id WHERE u.usage_sn=@target AND a.user_id=@ownerId
    AND p.owner_id=@ownerId AND p.orders_sn=@order AND p.order_items_sn=@item)
   THROW 51008,''Ownership or keys changed.'',1;
  SET @now=CONVERT(datetime2(3),SYSUTCDATETIME() AT TIME ZONE ''UTC'' AT TIME ZONE ''Taipei Standard Time'');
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
        CASE @action WHEN ''Reverse'' THEN -1 WHEN ''Consume'' THEN 1 END deducted,
        (SELECT COUNT(*) FROM dbo.sdt_ticket_pass WHERE pass_id=u.pass_id) pass_matches,
        (SELECT COUNT(*) FROM dbo.orders oh JOIN dbo.order_items di ON di.orders_sn=oh.orders_sn
         WHERE oh.orders_sn=p.orders_sn AND di.order_items_sn=p.order_items_sn) key_matches,
        (SELECT COUNT(*) FROM dbo.sdt_ticket_pass WHERE owner_id=p.owner_id AND valid_status=''Active'' AND pass_sn<>p.pass_sn) other_active,
        (SELECT COUNT(*) FROM dbo.sdt_ticket_pass WHERE renewed_from_pass_sn=p.pass_sn
          AND valid_status NOT IN (''UnActive'',''Cancelled'')) successors,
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
    SELECT COUNT(*) items, COUNT(CASE WHEN b.processing_state=''Completed'' THEN 1 END) completed
    FROM dbo.class_processing_item b JOIN dbo.class_processing_job j ON j.job_sn=b.job_sn
    WHERE j.phase=''B'' AND j.cls_scdle_arnge_sn=a.cls_scdle_arnge_sn
      AND b.user_id=a.user_id AND b.attendance_sn=u.attendance_sn
 ) settlement
 OUTER APPLY (
    SELECT MIN(v.usage_sn) original_sn, MAX(v.usage_sn) last_sn, COUNT(*) history_count,
      MAX(CASE WHEN v.usage_action=''Reverse'' THEN v.usage_sn END) reverse_sn,
      MAX(CASE WHEN v.reinstates_reverse_sn IS NOT NULL THEN v.usage_sn END) restored_sn,
      SUM(v.invalid_row) invalid_rows
    FROM (SELECT w.*, CASE WHEN w.pass_id=u.pass_id AND w.recorded_at IS NOT NULL AND w.usage_dt=c.cls_scdle_arnge_et
        AND w.credits_before_snapshot BETWEEN 0 AND p.credits_total AND w.rem_credits_snapshot BETWEEN 0 AND p.credits_total
        AND CONVERT(bigint,w.credits_before_snapshot)-w.deducted_credits=w.rem_credits_snapshot
        AND ((w.prev_sn IS NULL AND w.usage_action=''Consume'' AND w.usage_type IN (''Manual'',''Auto_Settlement'')
           AND w.deducted_credits=1 AND w.reversed_usage_sn IS NULL AND w.reinstates_reverse_sn IS NULL)
         OR (w.prev_action=''Consume'' AND w.usage_type=''Manual'' AND w.usage_action=''Reverse'' AND w.deducted_credits=-1
           AND w.reversed_usage_sn=w.prev_sn AND w.reinstates_reverse_sn IS NULL)
         OR (w.prev_action=''Reverse'' AND w.usage_type=''Manual'' AND w.usage_action=''Consume'' AND w.deducted_credits=1
           AND w.reinstates_reverse_sn=w.prev_sn AND w.reversed_usage_sn IS NULL))
        THEN 0 ELSE 1 END invalid_row
      FROM (SELECT l.*, LAG(usage_sn) OVER(ORDER BY usage_sn) prev_sn,
                 LAG(usage_action) OVER(ORDER BY usage_sn) prev_action
          FROM dbo.sdt_ticket_usage_log l WITH(UPDLOCK,HOLDLOCK) WHERE l.attendance_sn=u.attendance_sn) w) v
 ) h
 OUTER APPLY (
    SELECT COUNT(*) live_count, SUM(q.linked) consumed_links
    FROM (SELECT CASE WHEN reservation_state=''Consumed'' AND pass_sn=p.pass_sn AND usage_sn=h.original_sn
           THEN 1 ELSE 0 END linked
          FROM dbo.sdt_ticket_credit_reservation WITH(UPDLOCK,HOLDLOCK) WHERE attendance_sn=u.attendance_sn
          AND reservation_state IN (''Consumed'',''Reserved'',''Fixed'',''NeedsReview'')) q
 ) r
 OUTER APPLY (
    SELECT COALESCE(SUM(CASE WHEN reservation_state IN (''Reserved'',''Fixed'') THEN CONVERT(bigint,reserved_credits) END),0) held,
           COUNT(CASE WHEN reservation_state=''NeedsReview'' THEN 1 END) needs_review
    FROM dbo.sdt_ticket_credit_reservation WITH(UPDLOCK,HOLDLOCK) WHERE pass_sn=p.pass_sn
 ) holds
), balances AS (
 SELECT *, CONVERT(bigint,expected_before)-deducted expected_after FROM evidence
), decision AS (
 SELECT *, CASE
  WHEN deducted IS NULL THEN ''InvalidAction''
  WHEN usage_action IS NULL THEN ''MissingUsage''
  WHEN usr_id IS NULL OR start_at IS NULL OR end_at IS NULL OR pass_sn IS NULL THEN ''MissingRelation''
  WHEN pass_matches<>1 OR attendance_pass IS NULL OR attendance_pass<>pass_id THEN ''WrongPass''
  WHEN header_key IS NULL THEN ''MissingOrder''
  WHEN item_key IS NULL THEN ''MissingItem''
  WHEN key_matches<>1 THEN ''KeyMismatch''
  WHEN buyer_id IS NULL OR owner_id IS NULL OR buyer_id<>owner_id OR owner_id<>user_id THEN ''OwnerMismatch''
  WHEN CASE WHEN header_state=''Paid'' AND item_state=''Paid'' AND paid_at IS NOT NULL THEN 1
            WHEN header_state=''UnPaid'' AND item_state=''UnPaid'' AND paid_at IS NULL THEN 1 ELSE 0 END=0 THEN ''PaymentMismatch''
  WHEN valid_status=''Depleted'' OR credits_remaining<=0 THEN ''Depleted''
  WHEN valid_status=''Expire'' OR (plan_code<>''SINGLE'' AND valid_edate<CONVERT(date,@now)) THEN ''Expired''
  WHEN successors>0 OR current_pass IS NULL OR current_pass<>pass_id THEN ''SuccessorOrNotCurrent''
  WHEN other_active>0 THEN ''MultipleActive''
  WHEN CASE WHEN kind=''PACK'' AND valid_status=''Active'' AND ended_at IS NULL
       AND (plan_code=''SINGLE'' OR CONVERT(date,@now) BETWEEN valid_sdate AND valid_edate) THEN 1 ELSE 0 END=0 THEN ''InvalidPass''
  WHEN CASE WHEN attendance_status IN (''CheckIn'',''CheckOut'') AND eligibility=''Eligible'' AND check_in IS NOT NULL
       AND session_status<>''Cancel'' AND end_at<=@now AND start_at<end_at THEN 1 ELSE 0 END=0 THEN ''InvalidAttendance''
  WHEN items<>1 OR completed<>1 THEN ''IncompleteSettlement''
  WHEN invalid_rows<>0 OR EXISTS (SELECT 1 FROM dbo.sdt_ticket_usage_log z JOIN dbo.sdt_ticket_usage_log v
     ON v.usage_sn IN (z.reversed_usage_sn,z.reinstates_reverse_sn)
     WHERE v.attendance_sn=balances.attendance_sn AND (z.attendance_sn IS NULL OR z.attendance_sn<>v.attendance_sn)) THEN ''InvalidHistory''
  WHEN last_sn<>@target OR history_count>2 OR usage_action=@action THEN ''RepeatedOrWrongAction''
  WHEN needs_review>0 THEN ''NeedsReview''
  WHEN live_count<>1 OR consumed_links<>1 THEN ''ReservationConflict''
  WHEN expected_before BETWEEN 1 AND credits_total AND expected_after BETWEEN 1 AND credits_total
       AND expected_before>=protected_credits AND expected_after>=protected_credits
       AND summary_balance=expected_before THEN ''Eligible''
  ELSE ''BalanceConflict'' END reason_code
 FROM balances
)
 SELECT @code=reason_code,@before=expected_before,@after=TRY_CONVERT(int,expected_after),
        @att=attendance_sn,@sn=pass_sn,@pass=pass_id,@end=end_at,@session=session_sn
 FROM decision WHERE owner_id=@ownerId AND orders_sn=@order AND order_items_sn=@item;
 IF @code IS NULL THROW 51008,''Target changed.'',1;
 IF @code IN (''InvalidHistory'',''RepeatedOrWrongAction'') THROW 51011,@code,1;
 IF @code IN (''NeedsReview'',''ReservationConflict'') THROW 51012,@code,1;
 IF @code IN (''BalanceConflict'',''Depleted'') THROW 51013,@code,1;
 IF @code=''IncompleteSettlement'' THROW 51010,@code,1;
 IF @code<>''Eligible'' THROW 51009,@code,1;

  SELECT @state=(SELECT ''09'' version_id,@target target_sn,@action action_name,@reason reason,@login actor,
   (SELECT * FROM dbo.orders WHERE orders_sn=@order FOR JSON PATH) header_state,
   (SELECT * FROM dbo.order_items WHERE order_items_sn=@item FOR JSON PATH) item_state,
   (SELECT * FROM dbo.cls_scdle_arnge WHERE cls_scdle_arnge_sn=@session FOR JSON PATH) course_state,
   (SELECT * FROM dbo.sdt_att_record WHERE sdt_att_record_sn=@att FOR JSON PATH) attendance_state,
   (SELECT * FROM dbo.sdt_ticket_pass WHERE owner_id=@ownerId ORDER BY pass_sn FOR JSON PATH) pass_state,
   (SELECT * FROM dbo.sdt_ticket_usage_log WHERE attendance_sn=@att ORDER BY usage_sn FOR JSON PATH) history,
   (SELECT * FROM dbo.sdt_ticket_credit_reservation WHERE pass_sn=@sn ORDER BY reservation_sn FOR JSON PATH) holds
   FOR JSON PATH);
  SET @fingerprint=HASHBYTES(''SHA2_256'',@state);
  IF @mode=''Preview''
  BEGIN
   INSERT dbo.credit_correction_operation(operation_id,target_sn,action,reason,operator_login,created_at,expected_before,expected_after,snapshot_hash)
   VALUES(@operation,@target,@action,@reason,@login,@now,@before,@after,@fingerprint);
   IF @@ROWCOUNT<>1 THROW 51019,''Preview missing.'',1;
  END
  ELSE
  BEGIN
   IF @stored<>@fingerprint THROW 51014,''Preview changed. Create a new preview.'',1;
   UPDATE dbo.sdt_ticket_pass SET credits_remaining=@after,update_dt=@now,update_pn=@login WHERE owner_id=@ownerId AND pass_sn=@sn AND credits_remaining=@before;
   IF @@ROWCOUNT<>1 THROW 51015,''Pass changed.'',1;
   INSERT dbo.sdt_ticket_usage_log(pass_id,usage_dt,usage_type,deducted_credits,rem_credits_snapshot,operator_id,remark,
    attendance_sn,usage_action,credits_before_snapshot,recorded_at,reversed_usage_sn,reinstates_reverse_sn)
   VALUES(@pass,@end,''Manual'',@before-@after,@after,@login,@reason,@att,@action,@before,@now,
    CASE WHEN @action=''Reverse'' THEN @target END,CASE WHEN @action=''Consume'' THEN @target END);
   IF @@ROWCOUNT<>1 THROW 51019,''Usage missing.'',1;
   SET @result=CONVERT(int,SCOPE_IDENTITY());
   UPDATE dbo.sdt_profile SET sdt_cur_ticket_remain_count=@after,sdt_cur_ticket_up_dt=@now WHERE usr_id=@student AND sdt_cur_ticket_id=@pass;
   IF @@ROWCOUNT<>1 THROW 51016,''Profile changed.'',1;
   UPDATE dbo.credit_correction_operation SET result_sn=@result,completed_at=@now WHERE operation_id=@operation AND result_sn IS NULL;
   IF @@ROWCOUNT<>1 THROW 51019,''Operation changed.'',1;
  END
 END
 COMMIT;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
 SELECT o.operation_id,o.operator_login,o.reason,o.action,o.target_sn,o.expected_before,o.expected_after,o.result_sn,
 o.created_at,o.completed_at,a.user_id,a.cls_scdle_arnge_sn,u.attendance_sn,u.pass_id
 FROM dbo.credit_correction_operation o JOIN dbo.sdt_ticket_usage_log u ON u.usage_sn=o.target_sn
 JOIN dbo.sdt_att_record a ON a.sdt_att_record_sn=u.attendance_sn WHERE o.operation_id=@operation;
 IF @@ROWCOUNT=0 THROW 51017,''Operation not found.'',1;
END';
  SET @changed=1;
 END
 SELECT DB_NAME() database_name,@current current_hash,@desired target_hash,
   CASE WHEN @changed=1 THEN 'APPLIED' WHEN @current=@desired THEN 'SKIP' ELSE 'PREVIEW' END deployment_status,
   (SELECT COUNT(*) FROM dbo.credit_correction_operation WHERE result_sn IS NULL) pending_previews;
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
