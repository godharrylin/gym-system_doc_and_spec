-- Read-only job-level integrity review. Set database name explicitly before use.
USE GymDBTest;

SELECT j.job_sn, j.cls_scdle_arnge_sn, j.phase, j.processing_state,
       j.last_error_code, j.last_error_message,
       j.class_start_at AS job_start_at, j.class_end_at AS job_end_at,
       s.cls_scdle_arnge_st AS session_start_at,
       s.cls_scdle_arnge_et AS session_end_at,
       j.processing_attempts, j.last_started_at, j.updated_at,
       (SELECT COUNT(*) FROM dbo.class_processing_item AS i WHERE i.job_sn = j.job_sn) AS item_count
FROM dbo.class_processing_job AS j
LEFT JOIN dbo.cls_scdle_arnge AS s
  ON s.cls_scdle_arnge_sn = j.cls_scdle_arnge_sn
WHERE j.processing_state = 'NeedsReview'
  AND j.last_error_code IN ('SESSION_MISSING', 'SESSION_SNAPSHOT_MISMATCH')
ORDER BY j.updated_at DESC, j.job_sn DESC;
