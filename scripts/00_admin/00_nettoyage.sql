-- Suppression des seuls objets du projet dans ORCLPDB. Rejouable: ne fait rien si rien n'existe.
-- Ne touche ni aux comptes Oracle, ni au profil DEFAULT, ni aux autres schemas.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK ON
SET LINESIZE 200
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  n NUMBER;
  PROCEDURE run(s VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE s;
    DBMS_OUTPUT.PUT_LINE('OK '||s);
  END;
BEGIN
  -- Refuser si un autre schema utilise les tablespaces du projet.
  SELECT COUNT(*) INTO n FROM dba_segments WHERE tablespace_name IN ('TS_ECOM_DATA','TS_ECOM_INDEX') AND owner NOT LIKE 'ECOM\_%' ESCAPE '\';
  IF n<>0 THEN RAISE_APPLICATION_ERROR(-20403,'Another schema uses the project tablespaces: stop'); END IF;
  FOR p IN (SELECT policy_name,entity_name FROM audit_unified_enabled_policies
            WHERE policy_name IN ('ECOM_LOGIN_FAILURES','ECOM_DELETE_SENSITIVE','ECOM_UPDATE_PRICE','ECOM_LAB_INSERT_COST')) LOOP
    IF p.entity_name='ALL USERS' THEN run('NOAUDIT POLICY '||p.policy_name);
    ELSE run('NOAUDIT POLICY '||p.policy_name||' BY '||p.entity_name); END IF;
  END LOOP;
  FOR p IN (SELECT DISTINCT policy_name FROM audit_unified_policies
            WHERE policy_name IN ('ECOM_LOGIN_FAILURES','ECOM_DELETE_SENSITIVE','ECOM_UPDATE_PRICE','ECOM_LAB_INSERT_COST')) LOOP
    run('DROP AUDIT POLICY '||p.policy_name);
  END LOOP;
  FOR s IN (SELECT sid,serial# ser FROM v$session WHERE username IN
            ('ECOM_OWNER','ECOM_OPERATEUR','ECOM_REPORTING','ECOM_RESTORE','ECOM_RECOVERED')) LOOP
    run('ALTER SYSTEM KILL SESSION '''||s.sid||','||s.ser||''' IMMEDIATE');
  END LOOP;
  FOR u IN (SELECT username FROM dba_users WHERE username IN
            ('ECOM_OWNER','ECOM_OPERATEUR','ECOM_REPORTING','ECOM_RESTORE','ECOM_RECOVERED','ECOM_INDEX_BENCH','ECOM_AUDIT_LAB')) LOOP
    run('DROP USER '||u.username||' CASCADE');
  END LOOP;
  FOR r IN (SELECT role FROM dba_roles WHERE role IN ('ROLE_OPERATEUR','ROLE_REPORTING')) LOOP run('DROP ROLE '||r.role); END LOOP;
  SELECT COUNT(*) INTO n FROM dba_profiles WHERE profile='PROFIL_APPLI';
  IF n>0 THEN run('DROP PROFILE PROFIL_APPLI CASCADE'); END IF;
  SELECT COUNT(*) INTO n FROM dba_directories WHERE directory_name='ECOM_BACKUP_DIR';
  IF n>0 THEN run('DROP DIRECTORY ECOM_BACKUP_DIR'); END IF;
  FOR t IN (SELECT tablespace_name FROM dba_tablespaces WHERE tablespace_name IN ('TS_ECOM_DATA','TS_ECOM_INDEX')) LOOP
    run('DROP TABLESPACE '||t.tablespace_name||' INCLUDING CONTENTS AND DATAFILES');
  END LOOP;
END;
/
PROMPT CLEANUP_PASS
EXIT SUCCESS
