-- Oracle-Ecommerce: incident on the isolated restored schema only.
-- Prerequisites: verified Data Pump T0 backup and clean restored copy.
-- Scenario: 3 post-T0 orders, then committed deletion of November 2025.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET TIMING ON
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED
SPOOL results/logs/recovery/02_scenario_incident.log
PROMPT === Baseline T0 restored copy ===
DECLARE
    n NUMBER;
    total NUMBER;
    reference_total NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM ECOM_RESTORE.CLIENTS;
    IF n<>20000 THEN RAISE_APPLICATION_ERROR(-20051,'Unexpected clients'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RESTORE.CATEGORIES;
    IF n<>30 THEN RAISE_APPLICATION_ERROR(-20052,'Unexpected categories'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RESTORE.PRODUITS;
    IF n<>5000 THEN RAISE_APPLICATION_ERROR(-20053,'Unexpected products'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RESTORE.COMMANDES;
    IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20054,'Unexpected orders; stop without deletion'); END IF;
    SELECT COUNT(*),SUM(quantite*prix_unitaire) INTO n,total FROM ECOM_RESTORE.LIGNES_COMMANDE;
    SELECT SUM(quantite*prix_unitaire) INTO reference_total FROM ECOM_OWNER.LIGNES_COMMANDE;
    IF n<>600000 OR total<>reference_total THEN RAISE_APPLICATION_ERROR(-20055,'Unexpected baseline lines or amount'); END IF;
    SELECT COUNT(*) INTO n FROM dba_constraints
      WHERE owner='ECOM_RESTORE' AND status='ENABLED' AND validated='VALIDATED';
    IF n<>36 THEN RAISE_APPLICATION_ERROR(-20056,'Unexpected validated constraints'); END IF;
END;
/
PROMPT BASELINE_T0_PASS
SELECT 'CLIENTS' table_name, COUNT(*) total FROM ECOM_RESTORE.CLIENTS
UNION ALL SELECT 'CATEGORIES',COUNT(*) FROM ECOM_RESTORE.CATEGORIES
UNION ALL SELECT 'PRODUITS',COUNT(*) FROM ECOM_RESTORE.PRODUITS
UNION ALL SELECT 'COMMANDES',COUNT(*) FROM ECOM_RESTORE.COMMANDES
UNION ALL SELECT 'LIGNES_COMMANDE',COUNT(*) FROM ECOM_RESTORE.LIGNES_COMMANDE;
SELECT SUM(quantite*prix_unitaire) montant_t0 FROM ECOM_RESTORE.LIGNES_COMMANDE;
PROMPT === Post-T0 normal activity: three orders, nine lines ===
DECLARE
    cid NUMBER;
    line_no NUMBER := 0;
BEGIN
    SELECT MIN(client_id) INTO cid FROM ECOM_RESTORE.CLIENTS;
    FOR i IN 1..3 LOOP
        INSERT INTO ECOM_RESTORE.COMMANDES(commande_id,client_id,date_commande,statut)
        VALUES(920000000+i,cid,SYSTIMESTAMP,'PAYEE');
        FOR p IN (
            SELECT produit_id,prix_courant FROM ECOM_RESTORE.PRODUITS
            ORDER BY produit_id FETCH FIRST 3 ROWS ONLY
        ) LOOP
            line_no := line_no + 1;
            INSERT INTO ECOM_RESTORE.LIGNES_COMMANDE(ligne_id,commande_id,produit_id,quantite,prix_unitaire)
            VALUES(920000000+line_no,920000000+i,p.produit_id,i,p.prix_courant);
        END LOOP;
    END LOOP;
    IF line_no<>9 THEN RAISE_APPLICATION_ERROR(-20057,'Expected 9 post-T0 lines'); END IF;
END;
/
COMMIT;
PROMPT POST_T0_COMMITTED
SELECT commande_id,date_commande FROM ECOM_RESTORE.COMMANDES
WHERE commande_id BETWEEN 920000001 AND 920000003 ORDER BY commande_id;
SELECT COUNT(*) nouvelles_lignes,SUM(quantite*prix_unitaire) nouveau_montant
FROM ECOM_RESTORE.LIGNES_COMMANDE WHERE commande_id BETWEEN 920000001 AND 920000003;
PROMPT === T1 before incident ===
SELECT COUNT(*) commandes_t1 FROM ECOM_RESTORE.COMMANDES;
SELECT COUNT(*) lignes_t1,SUM(quantite*prix_unitaire) montant_t1 FROM ECOM_RESTORE.LIGNES_COMMANDE;
SELECT COUNT(*) commandes_cible FROM ECOM_RESTORE.COMMANDES
WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00'
  AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
SELECT COUNT(*) lignes_cible,SUM(l.quantite*l.prix_unitaire) montant_cible
FROM ECOM_RESTORE.LIGNES_COMMANDE l JOIN ECOM_RESTORE.COMMANDES c ON c.commande_id=l.commande_id
WHERE c.date_commande>=TIMESTAMP '2025-11-01 00:00:00'
  AND c.date_commande<TIMESTAMP '2025-12-01 00:00:00';
SELECT SYSTIMESTAMP AS T1,CURRENT_SCN FROM v$database;
SPOOL OFF
SET HEADING OFF
SET PAGESIZE 0
SET FEEDBACK OFF
SPOOL results/logs/recovery/t1_timestamp.txt
SELECT TO_CHAR(SYSTIMESTAMP AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.FF3"Z"') FROM dual;
SPOOL OFF
SET HEADING ON
SET PAGESIZE 100
SET FEEDBACK ON
SPOOL results/logs/recovery/02_scenario_incident.log APPEND
PROMPT === Controlled accidental deletion: isolated clone only ===
DECLARE
    n_orders NUMBER;
    n_lines NUMBER;
    d_lines NUMBER;
    d_orders NUMBER;
BEGIN
    SELECT COUNT(*) INTO n_orders FROM ECOM_RESTORE.COMMANDES
    WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00'
      AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
    SELECT COUNT(*) INTO n_lines
    FROM ECOM_RESTORE.LIGNES_COMMANDE l
    JOIN ECOM_RESTORE.COMMANDES c ON c.commande_id=l.commande_id
    WHERE c.date_commande>=TIMESTAMP '2025-11-01 00:00:00'
      AND c.date_commande<TIMESTAMP '2025-12-01 00:00:00';
    IF n_orders<=0 OR n_lines<>3*n_orders THEN
        RAISE_APPLICATION_ERROR(-20058,'Unexpected incident scope; no deletion');
    END IF;
    DELETE FROM ECOM_RESTORE.LIGNES_COMMANDE l
    WHERE EXISTS (
        SELECT 1 FROM ECOM_RESTORE.COMMANDES c WHERE c.commande_id=l.commande_id
        AND c.date_commande>=TIMESTAMP '2025-11-01 00:00:00'
        AND c.date_commande<TIMESTAMP '2025-12-01 00:00:00'
    );
    d_lines:=SQL%ROWCOUNT;
    DELETE FROM ECOM_RESTORE.COMMANDES
    WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00'
      AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
    d_orders:=SQL%ROWCOUNT;
    IF d_orders<>n_orders OR d_lines<>n_lines THEN
        RAISE_APPLICATION_ERROR(-20059,'Unexpected deletion counts; rollback');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Deleted orders: '||d_orders);
    DBMS_OUTPUT.PUT_LINE('Deleted lines: '||d_lines);
END;
/
COMMIT;
PROMPT INCIDENT_COMMITTED
SELECT SYSTIMESTAMP AS INCIDENT_COMMIT_TIME FROM dual;
SELECT 'CLIENTS' table_name,COUNT(*) total FROM ECOM_RESTORE.CLIENTS
UNION ALL SELECT 'CATEGORIES',COUNT(*) FROM ECOM_RESTORE.CATEGORIES
UNION ALL SELECT 'PRODUITS',COUNT(*) FROM ECOM_RESTORE.PRODUITS
UNION ALL SELECT 'COMMANDES',COUNT(*) FROM ECOM_RESTORE.COMMANDES
UNION ALL SELECT 'LIGNES_COMMANDE',COUNT(*) FROM ECOM_RESTORE.LIGNES_COMMANDE;
SELECT COUNT(*) remaining_november_orders FROM ECOM_RESTORE.COMMANDES
WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00'
  AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
SELECT COUNT(*) lignes_apres,SUM(quantite*prix_unitaire) montant_apres FROM ECOM_RESTORE.LIGNES_COMMANDE;
SELECT COUNT(*) orphelins FROM ECOM_RESTORE.LIGNES_COMMANDE l
WHERE NOT EXISTS (SELECT 1 FROM ECOM_RESTORE.COMMANDES c WHERE c.commande_id=l.commande_id);
PROMPT === Main schema remains untouched ===
SELECT COUNT(*) commandes_principales FROM ECOM_OWNER.COMMANDES;
SELECT COUNT(*) lignes_principales FROM ECOM_OWNER.LIGNES_COMMANDE;
SPOOL OFF
EXIT SUCCESS
