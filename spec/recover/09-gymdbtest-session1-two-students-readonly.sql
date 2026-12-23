-- READ ONLY. A used 17:40 start / 17:50 cutoff; B/current use 17:35 / 17:45.
-- A skipped at 17:50 does not prove the student was outside at 17:45.
-- Review original evidence before deciding items 3 and 4; do not edit snapshots.
IF DB_NAME()<>N'GymDBTest' THROW 51600, 'Select GymDBTest before running.', 1;
SET NOCOUNT ON;

SELECT j.job_sn,j.phase,j.processing_state AS job_state,j.class_start_at,j.class_end_at,
       c.cls_scdle_arnge_st AS current_start,c.cls_scdle_arnge_et AS current_end,
       i.item_sn,i.user_id,i.processing_state AS item_state,i.result_code,
       i.result_message,i.attendance_sn
FROM dbo.class_processing_job j
JOIN dbo.class_processing_item i ON i.job_sn=j.job_sn
LEFT JOIN dbo.cls_scdle_arnge c ON c.cls_scdle_arnge_sn=j.cls_scdle_arnge_sn
WHERE j.cls_scdle_arnge_sn=1 AND i.user_id IN ('U0000000009','U0000000016')
ORDER BY i.user_id,j.phase;

SELECT device_record_sn,usr_id,direction,outcome,identity_kind,
       affects_presence,is_simulated,attendance_sn,
       requested_at,responded_at,device_record_dt,result_code
FROM dbo.device_record
WHERE usr_id IN ('U0000000009','U0000000016')
  AND ((responded_at>='2026-12-16T00:00:00' AND responded_at<'2026-12-17T00:00:00')
    OR (requested_at>='2026-12-16T00:00:00' AND requested_at<'2026-12-17T00:00:00')
    OR (device_record_dt>='2026-12-16T00:00:00' AND device_record_dt<'2026-12-17T00:00:00'))
ORDER BY usr_id,COALESCE(responded_at,requested_at,device_record_dt),device_record_sn;

SELECT * FROM dbo.sdt_presence_correction_log
WHERE user_id IN ('U0000000009','U0000000016')
  AND corrected_at>='2026-12-16T00:00:00' AND corrected_at<'2026-12-17T00:00:00'
ORDER BY user_id,corrected_at;

SELECT * FROM dbo.sdt_att_record
WHERE user_id IN ('U0000000009','U0000000016') AND cls_scdle_arnge_sn=1;
