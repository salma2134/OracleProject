WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 240
SET PAGESIZE 100
SET TRIMSPOOL ON
SET SQLBLANKLINES ON
SET DEFINE OFF
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED

-- Vulnerable version exists ONLY in a locked schema-only lab with synthetic test names.
-- Neither PUBLIC nor any application role receives EXECUTE on it.
SPOOL results/logs/security/10_injection_demo.log
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM dba_users WHERE username='ECOM_AUDIT_LAB' AND authentication_type='NONE';
 IF n<>1 THEN RAISE_APPLICATION_ERROR(-20360,'Expected isolated schema-only audit lab'); END IF;
 SELECT COUNT(*) INTO n FROM dba_tables WHERE owner='ECOM_AUDIT_LAB' AND table_name='CLIENTS_TEST';
 IF n=0 THEN
  EXECUTE IMMEDIATE 'CREATE TABLE ECOM_AUDIT_LAB.CLIENTS_TEST TABLESPACE TS_ECOM_DATA AS SELECT client_id,nom FROM ECOM_OWNER.CLIENTS';
 END IF;
END;
/
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM ECOM_AUDIT_LAB.CLIENTS_TEST;
 IF n<>20000 THEN RAISE_APPLICATION_ERROR(-20361,'Unexpected demo dataset'); END IF;
 SELECT COUNT(*) INTO n FROM (SELECT client_id,nom FROM ECOM_OWNER.CLIENTS
 MINUS SELECT client_id,nom FROM ECOM_AUDIT_LAB.CLIENTS_TEST);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20362,'Lab clients differ from original'); END IF;
 SELECT COUNT(*) INTO n FROM dba_tab_privs WHERE owner='ECOM_AUDIT_LAB' AND table_name IN ('CLIENTS_TEST','RECHERCHER_CLIENTS_VULN');
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20363,'Lab objects must not have application grants'); END IF;
END;
/
CREATE OR REPLACE PROCEDURE ECOM_AUDIT_LAB.RECHERCHER_CLIENTS_VULN(
 p_nom IN VARCHAR2, p_result OUT SYS_REFCURSOR
) AUTHID DEFINER AS
BEGIN
 -- Intentionally vulnerable teaching example. Isolated, SELECT-only test data.
 OPEN p_result FOR 'SELECT client_id FROM ECOM_AUDIT_LAB.CLIENTS_TEST WHERE nom = '''||p_nom||'''';
END;
/
SHOW ERRORS PROCEDURE ECOM_AUDIT_LAB.RECHERCHER_CLIENTS_VULN
CREATE OR REPLACE PROCEDURE ECOM_OWNER.RECHERCHER_CLIENTS(
 p_nom IN VARCHAR2, p_result OUT SYS_REFCURSOR
) AUTHID DEFINER AS
BEGIN
 -- Bind parameter, never concatenate user input. Return only matching client IDs.
 OPEN p_result FOR 'SELECT client_id FROM ECOM_OWNER.CLIENTS WHERE nom = :nom' USING p_nom;
END;
/
SHOW ERRORS PROCEDURE ECOM_OWNER.RECHERCHER_CLIENTS
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM dba_objects WHERE object_type='PROCEDURE' AND status='VALID'
 AND ((owner='ECOM_AUDIT_LAB' AND object_name='RECHERCHER_CLIENTS_VULN') OR (owner='ECOM_OWNER' AND object_name='RECHERCHER_CLIENTS'));
 IF n<>2 THEN RAISE_APPLICATION_ERROR(-20364,'Procedure compilation failed'); END IF;
 SELECT COUNT(*) INTO n FROM dba_tab_privs WHERE owner='ECOM_OWNER' AND table_name='RECHERCHER_CLIENTS'
 AND (grantee<>'ROLE_OPERATEUR' OR privilege<>'EXECUTE');
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20365,'Unexpected grants on corrected procedure'); END IF;
END;
/
VARIABLE normal_expected NUMBER
VARIABLE normal_vuln NUMBER
VARIABLE normal_safe NUMBER
VARIABLE injection_vuln NUMBER
VARIABLE injection_safe NUMBER
DECLARE
 normal_name VARCHAR2(100);
 test_input VARCHAR2(100):=q'[' OR '1'='1]';
 cur SYS_REFCURSOR;
 FUNCTION consume(c IN OUT SYS_REFCURSOR) RETURN NUMBER IS
  id NUMBER;
  cnt NUMBER:=0;
 BEGIN
  LOOP
   FETCH c INTO id;
   EXIT WHEN c%NOTFOUND;
   cnt:=cnt+1;
  END LOOP;
  CLOSE c;
  RETURN cnt;
 END;
BEGIN
 SELECT MIN(nom) INTO normal_name FROM ECOM_OWNER.CLIENTS WHERE INSTR(nom,CHR(39))=0;
 SELECT COUNT(*) INTO :normal_expected FROM ECOM_OWNER.CLIENTS WHERE nom=normal_name;
 -- Test both versions for an ordinary name chosen from synthetic data.
 ECOM_AUDIT_LAB.RECHERCHER_CLIENTS_VULN(normal_name,cur);
 :normal_vuln:=consume(cur);
 ECOM_OWNER.RECHERCHER_CLIENTS(normal_name,cur);
 :normal_safe:=consume(cur);
 -- Same controlled input against the vulnerable and bound versions.
 ECOM_AUDIT_LAB.RECHERCHER_CLIENTS_VULN(test_input,cur);
 :injection_vuln:=consume(cur);
 ECOM_OWNER.RECHERCHER_CLIENTS(test_input,cur);
 :injection_safe:=consume(cur);
 IF :normal_expected=0 OR :normal_vuln<>:normal_expected OR :normal_safe<>:normal_expected
 OR :injection_vuln<>20000 OR :injection_safe<>0 THEN
   RAISE_APPLICATION_ERROR(-20366,'Unexpected search test result');
 END IF;
END;
/
COLUMN test_case FORMAT A20
SELECT 'NORMAL_NAME' AS test_case,:normal_expected AS expected,:normal_vuln AS vulnerable_rows,:normal_safe AS safe_rows FROM dual
UNION ALL SELECT 'CONTROLLED_INPUT',0,:injection_vuln,:injection_safe FROM dual;
GRANT EXECUTE ON ECOM_OWNER.RECHERCHER_CLIENTS TO ROLE_OPERATEUR;
SELECT owner,table_name,grantee,privilege FROM dba_tab_privs
WHERE (owner='ECOM_OWNER' AND table_name='RECHERCHER_CLIENTS') OR (owner='ECOM_AUDIT_LAB' AND table_name='RECHERCHER_CLIENTS_VULN');
PROMPT INJECTION_DEMO_PASS
SPOOL OFF
EXIT SUCCESS
