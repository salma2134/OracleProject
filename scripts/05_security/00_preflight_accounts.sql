WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK ON
SET LINESIZE 240
SET PAGESIZE 100
SET TRIMSPOOL ON
SET SQLBLANKLINES ON
ALTER SESSION SET CONTAINER=ORCLPDB;

-- No DDL or DML. Inventory of password management and audit.
SPOOL results/logs/security/00_preflight_accounts.log
SHOW CON_NAME
COLUMN username FORMAT A30
COLUMN profile FORMAT A20
COLUMN account_status FORMAT A22
COLUMN authentication_type FORMAT A18
SELECT username,account_status,profile,authentication_type FROM dba_users
WHERE username IN ('ECOM_OWNER','ECOM_OPERATEUR','ECOM_REPORTING') ORDER BY username;
SELECT object_name,status FROM dba_objects WHERE owner='SYS'
AND object_type='FUNCTION' AND object_name IN ('ORA12C_VERIFY_FUNCTION','ORA12C_STRONG_VERIFY_FUNCTION','ORA12C_STIG_VERIFY_FUNCTION');
SELECT profile,resource_name,limit FROM dba_profiles WHERE profile IN ('PROFIL_APPLI','DEFAULT')
AND resource_name IN ('FAILED_LOGIN_ATTEMPTS','PASSWORD_LOCK_TIME','PASSWORD_LIFE_TIME','PASSWORD_GRACE_TIME','PASSWORD_VERIFY_FUNCTION')
ORDER BY profile,resource_name;
SELECT grantee,granted_role FROM dba_role_privs
WHERE grantee IN ('ECOM_OWNER','ECOM_OPERATEUR','ECOM_REPORTING') ORDER BY 1,2;
SELECT grantee,privilege FROM dba_sys_privs WHERE grantee IN ('ECOM_OWNER','ECOM_OPERATEUR','ECOM_REPORTING','ROLE_OPERATEUR','ROLE_REPORTING') ORDER BY 1,2;
SELECT grantee,owner,table_name,privilege FROM dba_tab_privs
WHERE owner='ECOM_OWNER' AND grantee IN ('PUBLIC','ROLE_OPERATEUR','ROLE_REPORTING') ORDER BY 1,3,4;
SELECT username,account_status,profile FROM dba_users WHERE account_status LIKE 'OPEN%' ORDER BY username;
SELECT parameter,value FROM v$option WHERE parameter='Unified Auditing';
SELECT policy_name,enabled_option,entity_name,success,failure
FROM audit_unified_enabled_policies ORDER BY policy_name,entity_name;
PROMPT SECURITY_PREFLIGHT COMPLETE
SPOOL OFF
EXIT SUCCESS
