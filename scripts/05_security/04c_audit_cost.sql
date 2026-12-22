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
SET LONG 4000
ALTER SESSION SET CONTAINER=ORCLPDB;

-- Measure audit records for one set-based INSERT of 10000 order lines.
-- All writes target ECOM_AUDIT_LAB; rollback after measurement. No main data changes.
SPOOL results/logs/security/07_audit_cost.log
VARIABLE run_tag VARCHAR2(64)
VARIABLE max_cmd NUMBER
VARIABLE max_line NUMBER
BEGIN
 :run_tag:='ECOM_COST_'||TO_CHAR(SYSTIMESTAMP,'YYYYMMDDHH24MISSFF6');
 DBMS_SESSION.SET_IDENTIFIER(:run_tag);
 SELECT MAX(commande_id) INTO :max_cmd FROM ECOM_AUDIT_LAB.COMMANDES;
 SELECT MAX(ligne_id) INTO :max_line FROM ECOM_AUDIT_LAB.LIGNES_COMMANDE;
END;
/
DECLARE n NUMBER; target NUMBER;
BEGIN
 SELECT COUNT(*) INTO target FROM ECOM_OWNER.COMMANDES WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00' AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
 SELECT COUNT(*) INTO n FROM ECOM_AUDIT_LAB.COMMANDES;
 IF n<>200000-target THEN RAISE_APPLICATION_ERROR(-20335,'Replay must be completed before cost test'); END IF;
 SELECT COUNT(*) INTO n FROM ECOM_AUDIT_LAB.LIGNES_COMMANDE;
 IF n<>600000-3*target THEN RAISE_APPLICATION_ERROR(-20336,'Unexpected lab lines'); END IF;
END;
/
INSERT INTO ECOM_AUDIT_LAB.COMMANDES(commande_id,client_id,date_commande,statut)
SELECT :max_cmd+ROW_NUMBER() OVER (ORDER BY commande_id),client_id,date_commande,statut
FROM (SELECT commande_id,client_id,date_commande,statut FROM ECOM_AUDIT_LAB.COMMANDES ORDER BY commande_id FETCH FIRST 10000 ROWS ONLY);
INSERT INTO ECOM_AUDIT_LAB.LIGNES_COMMANDE(ligne_id,commande_id,produit_id,quantite,prix_unitaire)
SELECT :max_line+ROW_NUMBER() OVER (ORDER BY c.commande_id),c.commande_id,p.produit_id,1,p.prix_courant
FROM ECOM_AUDIT_LAB.COMMANDES c
CROSS JOIN (SELECT produit_id,prix_courant FROM ECOM_AUDIT_LAB.PRODUITS ORDER BY produit_id FETCH FIRST 1 ROW ONLY) p
WHERE c.commande_id>:max_cmd;
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM ECOM_AUDIT_LAB.LIGNES_COMMANDE WHERE ligne_id>:max_line;
 IF n<>10000 THEN RAISE_APPLICATION_ERROR(-20337,'Expected 10000 inserted lines'); END IF;
END;
/
ROLLBACK;
EXEC DBMS_AUDIT_MGMT.FLUSH_UNIFIED_AUDIT_TRAIL;
COLUMN run_tag FORMAT A38
SELECT :run_tag AS run_tag,10000 AS tested_lines,COUNT(*) AS audit_records,
 NVL(SUM(DBMS_LOB.GETLENGTH(sql_text)),0) AS sql_text_chars,
 NVL(SUM(DBMS_LOB.GETLENGTH(sql_binds)),0) AS bind_text_chars
FROM unified_audit_trail WHERE client_identifier=:run_tag
AND object_schema='ECOM_AUDIT_LAB' AND object_name='LIGNES_COMMANDE'
AND action_name='INSERT' AND return_code=0 AND unified_audit_policies LIKE '%ECOM_LAB_INSERT_COST%';
DECLARE n NUMBER; target NUMBER;
BEGIN
 SELECT COUNT(*) INTO target FROM ECOM_OWNER.COMMANDES WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00' AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
 SELECT COUNT(*) INTO n FROM unified_audit_trail WHERE client_identifier=:run_tag
 AND object_schema='ECOM_AUDIT_LAB' AND object_name='LIGNES_COMMANDE'
 AND action_name='INSERT' AND return_code=0 AND unified_audit_policies LIKE '%ECOM_LAB_INSERT_COST%';
 IF n=0 THEN RAISE_APPLICATION_ERROR(-20338,'No audit record captured for insert'); END IF;
 SELECT COUNT(*) INTO n FROM ECOM_AUDIT_LAB.LIGNES_COMMANDE;
 IF n<>600000-3*target THEN RAISE_APPLICATION_ERROR(-20339,'Rollback did not restore lab line count'); END IF;
 SELECT COUNT(*) INTO n FROM ECOM_AUDIT_LAB.COMMANDES;
 IF n<>200000-target THEN RAISE_APPLICATION_ERROR(-20340,'Rollback did not restore lab order count'); END IF;
END;
/
PROMPT AUDIT_COST_PASS
SPOOL OFF
EXIT SUCCESS
