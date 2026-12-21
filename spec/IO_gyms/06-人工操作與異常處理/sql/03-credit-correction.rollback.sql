IF DB_NAME()<>'GymDB' OR @@TRANCOUNT=0 THROW 51000,'Expected GymDB deployment transaction.',1;
IF OBJECT_ID('dbo.credit_correction_operation','U') IS NULL THROW 51018,'Correction table not found.',1;
IF EXISTS(SELECT 1 FROM dbo.credit_correction_operation WITH(TABLOCKX,HOLDLOCK))
 THROW 51019,'Operation history exists. Preserve audit data and revoke access instead.',1;
IF EXISTS(SELECT 1 FROM sys.database_role_members WHERE role_principal_id=DATABASE_PRINCIPAL_ID('gym_credit_operator'))
 THROW 51020,'DBA must remove operator role memberships before rollback.',1;
DROP PROCEDURE dbo.gym_credit_correct;
DROP PROCEDURE dbo.gym_credit_lookup;
DROP TABLE dbo.credit_correction_operation;
DROP ROLE gym_credit_operator;
