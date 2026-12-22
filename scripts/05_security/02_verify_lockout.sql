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

-- Run after the six failed login attempts. Read-only apart from audit flush.
SPOOL results/logs/security/03_lockout_and_audit.log
COLUMN username FORMAT A24
COLUMN account_status FORMAT A22
SELECT username,account_status,lock_date,profile FROM dba_users WHERE username='ECOM_OPERATEUR';
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM dba_users WHERE username='ECOM_OPERATEUR' AND account_status LIKE '%LOCKED%';
 IF n<>1 THEN RAISE_APPLICATION_ERROR(-20308,'Operator not locked'); END IF;
END;
/
EXEC DBMS_AUDIT_MGMT.FLUSH_UNIFIED_AUDIT_TRAIL;
COLUMN dbusername FORMAT A20
COLUMN userhost FORMAT A32
COLUMN action_name FORMAT A18
COLUMN unified_audit_policies FORMAT A70
SELECT event_timestamp,dbusername,userhost,action_name,return_code,unified_audit_policies
FROM unified_audit_trail
WHERE dbusername='ECOM_OPERATEUR' AND action_name='LOGON' AND return_code IN (1017,28000)
AND event_timestamp >= SYSTIMESTAMP - INTERVAL '30' MINUTE
ORDER BY event_timestamp DESC FETCH FIRST 20 ROWS ONLY;
PROMPT LOCKED_ACCOUNT_CONFIRMED
SPOOL OFF
EXIT SUCCESS
