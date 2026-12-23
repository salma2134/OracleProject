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

SPOOL results/logs/security/08_privacy_config.log
PROMPT === Personal-data classification ===
COLUMN column_name FORMAT A20
COLUMN classification FORMAT A36
SELECT column_name,CASE
 WHEN column_name IN ('NOM','PRENOM','EMAIL','TELEPHONE','ADRESSE') THEN 'DIRECT_IDENTIFIER'
 WHEN column_name IN ('CLIENT_ID','VILLE','REGION') THEN 'INDIRECT_IDENTIFIER'
 ELSE 'REVIEW_REQUIRED' END AS classification
FROM dba_tab_columns WHERE owner='ECOM_OWNER' AND table_name='CLIENTS' ORDER BY column_id;
PROMPT === PUBLIC grants on project objects ===
SELECT grantee,table_name,privilege FROM dba_tab_privs WHERE owner='ECOM_OWNER' AND grantee='PUBLIC';
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM dba_tab_privs WHERE owner='ECOM_OWNER' AND grantee='PUBLIC';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20350,'PUBLIC has grants: review before changing them'); END IF;
 SELECT COUNT(*) INTO n FROM dba_col_privs WHERE owner='ECOM_OWNER' AND grantee IN ('PUBLIC','ECOM_REPORTING','ROLE_REPORTING');
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20351,'Unexpected column grants'); END IF;
 SELECT COUNT(*) INTO n FROM dba_sys_privs WHERE grantee IN ('ECOM_REPORTING','ROLE_REPORTING') AND privilege<>'CREATE SESSION';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20352,'Unexpected system privilege'); END IF;
 SELECT COUNT(*) INTO n FROM dba_role_privs WHERE (grantee='ECOM_REPORTING' AND granted_role<>'ROLE_REPORTING') OR grantee='ROLE_REPORTING';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20353,'Unexpected nested roles'); END IF;
 SELECT COUNT(*) INTO n FROM dba_tab_privs p
 WHERE p.grantee IN ('ECOM_REPORTING','ROLE_REPORTING') AND p.owner='ECOM_OWNER'
 AND (p.privilege<>'SELECT' OR NOT EXISTS
 (SELECT 1 FROM dba_views v WHERE v.owner=p.owner AND v.view_name=p.table_name));
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20354,'Reporting has unexpected access to non-view project objects'); END IF;
 SELECT COUNT(*) INTO n FROM dba_tab_privs p JOIN dba_tab_columns c
 ON c.owner=p.owner AND c.table_name=p.table_name
 WHERE p.owner='ECOM_OWNER' AND p.grantee IN ('ECOM_REPORTING','ROLE_REPORTING')
 AND c.column_name IN ('NOM','PRENOM','EMAIL','TELEPHONE','ADRESSE');
 -- Column NOM alone can be a product/category name; examine all view DDL in log.
 IF n<>0 THEN DBMS_OUTPUT.PUT_LINE('Review view definitions for ambiguous NOM or possible identifiers.'); END IF;
END;
/
-- Aggregate by region only; no customer identifier, no rows of individual data.
CREATE OR REPLACE VIEW ECOM_OWNER.V_CLIENTS_REPORTING_REGION AS
SELECT region,COUNT(*) AS nb_clients
FROM ECOM_OWNER.CLIENTS
GROUP BY region
HAVING COUNT(*)>=5;
GRANT SELECT ON ECOM_OWNER.V_CLIENTS_REPORTING_REGION TO ROLE_REPORTING;
COLUMN grantee FORMAT A22
COLUMN table_name FORMAT A30
COLUMN privilege FORMAT A12
SELECT grantee,table_name,privilege FROM dba_tab_privs
WHERE owner='ECOM_OWNER' AND grantee IN ('ECOM_REPORTING','ROLE_REPORTING','PUBLIC')
ORDER BY grantee,table_name,privilege;
PROMPT === Review definitions of every reporting view ===
COLUMN view_name FORMAT A32
COLUMN text FORMAT A110
SELECT view_name,text FROM dba_views WHERE owner='ECOM_OWNER' AND view_name IN
(SELECT table_name FROM dba_tab_privs WHERE owner='ECOM_OWNER' AND grantee IN ('ECOM_REPORTING','ROLE_REPORTING') AND privilege='SELECT') ORDER BY view_name;
SELECT region,nb_clients FROM ECOM_OWNER.V_CLIENTS_REPORTING_REGION ORDER BY region;
PROMPT PRIVACY_VIEW_CONFIGURED
SPOOL OFF
EXIT SUCCESS
