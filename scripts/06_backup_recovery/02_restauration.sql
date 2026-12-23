-- Validation of recovery to T0, using a separate schema ECOM_RECOVERED.
-- ECOM_RESTORE retains the post-incident state for comparison.
-- ECOM_OWNER is preserved as the original T0 dataset.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET PAGESIZE 100
SET LINESIZE 220
SET FEEDBACK ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET TIMING ON
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED
SPOOL results/logs/recovery/03_validation_restauration.log
PROMPT === Recovered dataset ===
SELECT 'CLIENTS' table_name,COUNT(*) total FROM ECOM_RECOVERED.CLIENTS
UNION ALL SELECT 'CATEGORIES',COUNT(*) FROM ECOM_RECOVERED.CATEGORIES
UNION ALL SELECT 'PRODUITS',COUNT(*) FROM ECOM_RECOVERED.PRODUITS
UNION ALL SELECT 'COMMANDES',COUNT(*) FROM ECOM_RECOVERED.COMMANDES
UNION ALL SELECT 'LIGNES_COMMANDE',COUNT(*) FROM ECOM_RECOVERED.LIGNES_COMMANDE;
COLUMN montant FORMAT A30
SELECT 'T0_ORIGINAL' source,COUNT(*) lignes,TO_CHAR(SUM(quantite*prix_unitaire),'FM9999999999999990D00') montant
FROM ECOM_OWNER.LIGNES_COMMANDE
UNION ALL
SELECT 'T0_RECOVERED',COUNT(*),TO_CHAR(SUM(quantite*prix_unitaire),'FM9999999999999990D00')
FROM ECOM_RECOVERED.LIGNES_COMMANDE;
SELECT status,validated,COUNT(*) nombre FROM dba_constraints
WHERE owner='ECOM_RECOVERED' GROUP BY status,validated;
PROMPT === Referential integrity ===
SELECT 'COMMANDES-CLIENTS' relation,COUNT(*) orphelins FROM ECOM_RECOVERED.COMMANDES c LEFT JOIN ECOM_RECOVERED.CLIENTS cl ON c.client_id=cl.client_id WHERE cl.client_id IS NULL
UNION ALL SELECT 'PRODUITS-CATEGORIES',COUNT(*) FROM ECOM_RECOVERED.PRODUITS p LEFT JOIN ECOM_RECOVERED.CATEGORIES ca ON p.categorie_id=ca.categorie_id WHERE ca.categorie_id IS NULL
UNION ALL SELECT 'LIGNES-COMMANDES',COUNT(*) FROM ECOM_RECOVERED.LIGNES_COMMANDE l LEFT JOIN ECOM_RECOVERED.COMMANDES c ON l.commande_id=c.commande_id WHERE c.commande_id IS NULL
UNION ALL SELECT 'LIGNES-PRODUITS',COUNT(*) FROM ECOM_RECOVERED.LIGNES_COMMANDE l LEFT JOIN ECOM_RECOVERED.PRODUITS p ON l.produit_id=p.produit_id WHERE p.produit_id IS NULL;
PROMPT === Month control totals, T0 versus recovered ===
WITH original_months AS (
    SELECT TO_CHAR(c.date_commande,'YYYY-MM') mois,COUNT(DISTINCT c.commande_id) commandes,COUNT(l.ligne_id) lignes,SUM(l.quantite*l.prix_unitaire) montant
    FROM ECOM_OWNER.COMMANDES c JOIN ECOM_OWNER.LIGNES_COMMANDE l ON c.commande_id=l.commande_id
    GROUP BY TO_CHAR(c.date_commande,'YYYY-MM')
), recovered_months AS (
    SELECT TO_CHAR(c.date_commande,'YYYY-MM') mois,COUNT(DISTINCT c.commande_id) commandes,COUNT(l.ligne_id) lignes,SUM(l.quantite*l.prix_unitaire) montant
    FROM ECOM_RECOVERED.COMMANDES c JOIN ECOM_RECOVERED.LIGNES_COMMANDE l ON c.commande_id=l.commande_id
    GROUP BY TO_CHAR(c.date_commande,'YYYY-MM')
)
SELECT COALESCE(a.mois,b.mois) mois,a.commandes commandes_t0,b.commandes commandes_retour,
       a.lignes lignes_t0,b.lignes lignes_retour,
       TO_CHAR(a.montant,'FM9999999999999990D00') montant_t0,
       TO_CHAR(b.montant,'FM9999999999999990D00') montant_retour
FROM original_months a FULL OUTER JOIN recovered_months b ON a.mois=b.mois
ORDER BY mois;
PROMPT === Recovered November 2025 versus post-incident ===
SELECT 'INCIDENT' source,COUNT(*) commandes FROM ECOM_RESTORE.COMMANDES
WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00' AND date_commande<TIMESTAMP '2025-12-01 00:00:00'
UNION ALL
SELECT 'RECOVERED',COUNT(*) FROM ECOM_RECOVERED.COMMANDES
WHERE date_commande>=TIMESTAMP '2025-11-01 00:00:00' AND date_commande<TIMESTAMP '2025-12-01 00:00:00';
SELECT COUNT(*) restored_november_lines FROM ECOM_RECOVERED.LIGNES_COMMANDE l JOIN ECOM_RECOVERED.COMMANDES c ON l.commande_id=c.commande_id
WHERE c.date_commande>=TIMESTAMP '2025-11-01 00:00:00' AND c.date_commande<TIMESTAMP '2025-12-01 00:00:00';
PROMPT === Actual post-T0 activity missing from restored T0 ===
SELECT c.commande_id,c.date_commande FROM ECOM_RESTORE.COMMANDES c
WHERE c.commande_id BETWEEN 920000001 AND 920000003
AND NOT EXISTS (SELECT 1 FROM ECOM_RECOVERED.COMMANDES r WHERE r.commande_id=c.commande_id)
ORDER BY c.commande_id;
SELECT COUNT(*) lost_lines,TO_CHAR(SUM(l.quantite*l.prix_unitaire),'FM9999999999999990D00') lost_amount
FROM ECOM_RESTORE.LIGNES_COMMANDE l
WHERE l.commande_id BETWEEN 920000001 AND 920000003
AND NOT EXISTS (SELECT 1 FROM ECOM_RECOVERED.LIGNES_COMMANDE r WHERE r.ligne_id=l.ligne_id);
PROMPT RPO is calculated dynamically by the PowerShell master from T0 and T1.
PROMPT === Automated final checks ===
DECLARE
    n NUMBER;
    t0_amount NUMBER;
    recovered_amount NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM ECOM_RECOVERED.CLIENTS;
    IF n<>20000 THEN RAISE_APPLICATION_ERROR(-20101,'Client count'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RECOVERED.CATEGORIES;
    IF n<>30 THEN RAISE_APPLICATION_ERROR(-20102,'Category count'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RECOVERED.PRODUITS;
    IF n<>5000 THEN RAISE_APPLICATION_ERROR(-20103,'Product count'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RECOVERED.COMMANDES;
    IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20104,'Order count'); END IF;
    SELECT COUNT(*),SUM(quantite*prix_unitaire) INTO n,recovered_amount FROM ECOM_RECOVERED.LIGNES_COMMANDE;
    SELECT SUM(quantite*prix_unitaire) INTO t0_amount FROM ECOM_OWNER.LIGNES_COMMANDE;
    IF n<>600000 OR recovered_amount<>t0_amount THEN RAISE_APPLICATION_ERROR(-20105,'Line count or amount'); END IF;
    SELECT COUNT(*) INTO n FROM dba_constraints WHERE owner='ECOM_RECOVERED' AND status='ENABLED' AND validated='VALIDATED';
    IF n<>36 THEN RAISE_APPLICATION_ERROR(-20106,'Constraint count'); END IF;
    SELECT COUNT(*) INTO n FROM dba_constraints WHERE owner='ECOM_RECOVERED' AND (status<>'ENABLED' OR validated<>'VALIDATED');
    IF n<>0 THEN RAISE_APPLICATION_ERROR(-20107,'Invalid constraints'); END IF;
    WITH a AS (
        SELECT TO_CHAR(c.date_commande,'YYYY-MM') mois,COUNT(DISTINCT c.commande_id) commandes,COUNT(l.ligne_id) lignes,SUM(l.quantite*l.prix_unitaire) montant
        FROM ECOM_OWNER.COMMANDES c JOIN ECOM_OWNER.LIGNES_COMMANDE l ON c.commande_id=l.commande_id GROUP BY TO_CHAR(c.date_commande,'YYYY-MM')
    ), b AS (
        SELECT TO_CHAR(c.date_commande,'YYYY-MM') mois,COUNT(DISTINCT c.commande_id) commandes,COUNT(l.ligne_id) lignes,SUM(l.quantite*l.prix_unitaire) montant
        FROM ECOM_RECOVERED.COMMANDES c JOIN ECOM_RECOVERED.LIGNES_COMMANDE l ON c.commande_id=l.commande_id GROUP BY TO_CHAR(c.date_commande,'YYYY-MM')
    )
    SELECT COUNT(*) INTO n FROM a FULL OUTER JOIN b ON a.mois=b.mois
        WHERE a.mois IS NULL OR b.mois IS NULL OR a.commandes<>b.commandes OR a.lignes<>b.lignes OR a.montant<>b.montant;
    IF n<>0 THEN RAISE_APPLICATION_ERROR(-20108,'Monthly totals differ'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RESTORE.COMMANDES c
    WHERE c.commande_id BETWEEN 920000001 AND 920000003
    AND NOT EXISTS(SELECT 1 FROM ECOM_RECOVERED.COMMANDES r WHERE r.commande_id=c.commande_id);
    IF n<>3 THEN RAISE_APPLICATION_ERROR(-20109,'Unexpected lost order count'); END IF;
    SELECT COUNT(*) INTO n FROM ECOM_RESTORE.LIGNES_COMMANDE l
    WHERE l.commande_id BETWEEN 920000001 AND 920000003
    AND NOT EXISTS(SELECT 1 FROM ECOM_RECOVERED.LIGNES_COMMANDE r WHERE r.ligne_id=l.ligne_id);
    IF n<>9 THEN RAISE_APPLICATION_ERROR(-20110,'Unexpected lost line count'); END IF;
END;
/
PROMPT RECOVERY_VALIDATION_PASS
SELECT SYSTIMESTAMP AS RECOVERY_VALIDATED_AT FROM dual;
SPOOL OFF
EXIT SUCCESS
