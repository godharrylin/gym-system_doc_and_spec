-- Phase 09 rollback. Maintenance connection only. Stop operators and reconcile pending previews first.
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
DECLARE @desired binary(32)=@old, @current binary(32), @definition nvarchar(max),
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
  SELECT @att=u.attendance_sn,@pass=u.pass_id,@student=a.user_id,@session=a.cls_scdle_arnge_sn,@end=c.cls_scdle_arnge_et
  FROM dbo.sdt_ticket_usage_log u JOIN dbo.sdt_att_record a ON a.sdt_att_record_sn=u.attendance_sn
  JOIN dbo.cls_scdle_arnge c ON c.cls_scdle_arnge_sn=a.cls_scdle_arnge_sn
  WHERE u.usage_sn=@target AND a.sdt_att_record_status IN (''CheckIn'',''CheckOut'')
   AND a.sdt_att_record_ticket_eligibility_state=''Eligible'' AND a.sdt_att_record_ticket_id=u.pass_id
   AND c.cls_scdle_status<>''Cancel'' AND a.sdt_att_record_chk_in_time IS NOT NULL;
  IF NOT EXISTS(SELECT 1 FROM dbo.sdt_profile WITH(UPDLOCK,HOLDLOCK) WHERE usr_id=@student AND sdt_cur_ticket_id=@pass)
   THROW 51008,''Attendance or current pass requires individual review.'',1;
  SELECT @sn=p.pass_sn,@before=p.credits_remaining,@total=p.credits_total
  FROM dbo.sdt_ticket_pass p WITH(UPDLOCK,HOLDLOCK) JOIN dbo.order_items i ON i.order_items_sn=p.order_items_sn
  JOIN dbo.cls_scdle_arnge c ON c.cls_scdle_arnge_sn=@session
  WHERE p.owner_id=@student AND p.pass_id=@pass AND p.ticket_plan_kind_type=''PACK'' AND p.valid_status=''Active''
   AND p.ended_at IS NULL AND i.order_items_payment_state=''Paid'' AND i.order_items_paid_at<=DATEADD(minute,10,c.cls_scdle_arnge_st)
   AND (p.ticket_plan_kind_code=''SINGLE'' OR CONVERT(date,@now) BETWEEN p.valid_sdate AND p.valid_edate);
  IF @sn IS NULL OR @end>@now OR @before IS NULL OR @total IS NULL OR @before<=0 OR @before>@total
   OR EXISTS(SELECT 1 FROM dbo.sdt_ticket_pass WHERE owner_id=@student AND valid_status=''Active'' AND pass_sn<>@sn)
   OR EXISTS(SELECT 1 FROM dbo.sdt_ticket_pass WHERE renewed_from_pass_sn=@sn AND valid_status NOT IN (''UnActive'',''Cancelled''))
   THROW 51009,''Original active pack or successor requires individual review.'',1;
  IF NOT EXISTS(SELECT 1 FROM dbo.class_processing_item i JOIN dbo.class_processing_job j ON j.job_sn=i.job_sn
   WHERE j.phase=''B'' AND j.cls_scdle_arnge_sn=@session AND i.user_id=@student AND i.attendance_sn=@att AND i.processing_state=''Completed'')
   THROW 51010,''Personal settlement must be completed.'',1;
  SELECT u.*,LAG(usage_sn) OVER(ORDER BY usage_sn) prev_sn,LAG(usage_action) OVER(ORDER BY usage_sn) prev_action
  INTO #history FROM dbo.sdt_ticket_usage_log u WITH(UPDLOCK,HOLDLOCK) WHERE attendance_sn=@att;
  SELECT @original=MIN(usage_sn) FROM #history;
  IF EXISTS(SELECT 1 FROM #history WHERE pass_id IS NULL OR pass_id<>@pass OR usage_action IS NULL OR usage_type IS NULL
    OR recorded_at IS NULL OR usage_dt IS NULL OR credits_before_snapshot IS NULL OR rem_credits_snapshot IS NULL
    OR credits_before_snapshot<0 OR rem_credits_snapshot<0 OR deducted_credits IS NULL
    OR CONVERT(bigint,credits_before_snapshot)-deducted_credits<>rem_credits_snapshot
    OR CASE WHEN prev_sn IS NULL AND usage_action=''Consume'' AND usage_type IN (''Manual'',''Auto_Settlement'') AND usage_dt=@end
       AND deducted_credits=1 AND reversed_usage_sn IS NULL AND reinstates_reverse_sn IS NULL THEN 0
      WHEN prev_action=''Consume'' AND usage_type=''Manual'' AND usage_action=''Reverse'' AND deducted_credits=-1
       AND reversed_usage_sn=prev_sn AND reinstates_reverse_sn IS NULL THEN 0
      WHEN prev_action=''Reverse'' AND usage_type=''Manual'' AND usage_action=''Consume'' AND deducted_credits=1
       AND reinstates_reverse_sn=prev_sn AND reversed_usage_sn IS NULL THEN 0 ELSE 1 END=1)
   OR EXISTS(SELECT 1 FROM dbo.sdt_ticket_usage_log u JOIN #history h ON h.usage_sn IN(u.reversed_usage_sn,u.reinstates_reverse_sn)
    WHERE u.attendance_sn<>@att OR u.attendance_sn IS NULL)
   OR @target<>(SELECT MAX(usage_sn) FROM #history)
   OR NOT EXISTS(SELECT 1 FROM #history WHERE usage_sn=@target AND usage_action<>@action)
   OR (SELECT COUNT(*) FROM #history)>2
   THROW 51011,''Stale, repeated or inconsistent correction; inspect history.'',1;
  IF (SELECT COUNT(*) FROM dbo.sdt_ticket_credit_reservation WHERE attendance_sn=@att AND reservation_state IN (''Consumed'',''Reserved'',''Fixed'',''NeedsReview''))<>1
   OR NOT EXISTS(SELECT 1 FROM dbo.sdt_ticket_credit_reservation WHERE attendance_sn=@att AND pass_sn=@sn AND reservation_state=''Consumed'' AND usage_sn=@original)
   OR EXISTS(SELECT 1 FROM dbo.sdt_ticket_credit_reservation WHERE pass_sn=@sn AND reservation_state=''NeedsReview'')
   THROW 51012,''Credit holds require review.'',1;
  SELECT @held=COALESCE(SUM(CONVERT(bigint,reserved_credits)),0) FROM dbo.sdt_ticket_credit_reservation WITH(UPDLOCK,HOLDLOCK)
   WHERE pass_sn=@sn AND reservation_state IN (''Reserved'',''Fixed'');
  SET @after=@before+CASE @action WHEN ''Reverse'' THEN 1 ELSE -1 END;
  IF @before<@held OR @after<@held OR @after<=0 OR @after>@total THROW 51013,''Balance, depletion or reservation conflict.'',1;
  SELECT @state=(SELECT @att attendance,@session session_sn,@student student,@sn pass_sn,@before balance,@total total,@held held,
   (SELECT a.* FROM dbo.sdt_att_record a WHERE a.sdt_att_record_sn=@att FOR JSON PATH) attendance_state,
   (SELECT p.* FROM dbo.sdt_ticket_pass p WHERE p.pass_sn=@sn FOR JSON PATH) pass_state,
   (SELECT * FROM #history ORDER BY usage_sn FOR JSON PATH) history,
   (SELECT reservation_sn,reservation_state,updated_at FROM dbo.sdt_ticket_credit_reservation WHERE pass_sn=@sn ORDER BY reservation_sn FOR JSON PATH) holds
   FOR JSON PATH);
  SET @fingerprint=HASHBYTES(''SHA2_256'',@state);
  IF @mode=''Preview''
   INSERT dbo.credit_correction_operation(operation_id,target_sn,action,reason,operator_login,created_at,expected_before,expected_after,snapshot_hash)
   VALUES(@operation,@target,@action,@reason,@login,@now,@before,@after,@fingerprint);
  ELSE
  BEGIN
   IF @stored<>@fingerprint THROW 51014,''Preview changed. Create a new preview.'',1;
   UPDATE dbo.sdt_ticket_pass SET credits_remaining=@after,update_dt=@now,update_pn=@login WHERE pass_sn=@sn AND credits_remaining=@before;
   IF @@ROWCOUNT<>1 THROW 51015,''Pass changed.'',1;
   INSERT dbo.sdt_ticket_usage_log(pass_id,usage_dt,usage_type,deducted_credits,rem_credits_snapshot,operator_id,remark,
    attendance_sn,usage_action,credits_before_snapshot,recorded_at,reversed_usage_sn,reinstates_reverse_sn)
   VALUES(@pass,@end,''Manual'',@before-@after,@after,@login,@reason,@att,@action,@before,@now,
    CASE WHEN @action=''Reverse'' THEN @target END,CASE WHEN @action=''Consume'' THEN @target END);
   SET @result=CONVERT(int,SCOPE_IDENTITY());
   UPDATE dbo.sdt_profile SET sdt_cur_ticket_remain_count=@after,sdt_cur_ticket_up_dt=@now WHERE usr_id=@student AND sdt_cur_ticket_id=@pass;
   IF @@ROWCOUNT<>1 THROW 51016,''Profile changed.'',1;
   UPDATE dbo.credit_correction_operation SET result_sn=@result,completed_at=@now WHERE operation_id=@operation;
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
