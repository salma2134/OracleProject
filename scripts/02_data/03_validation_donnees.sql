WHENEVER SQLERROR EXIT SQL.SQLCODE
WHENEVER OSERROR EXIT FAILURE
SET PAGESIZE 100
SET LINESIZE 180
SET FEEDBACK ON
ALTER SESSION SET CONTAINER=ORCLPDB;
ALTER SESSION SET CURRENT_SCHEMA=ECOM_OWNER;
COLUMN table_name FORMAT A22
SELECT 'CLIENTS' table_name, COUNT(*) n FROM clients
UNION ALL SELECT 'CATEGORIES', COUNT(*) FROM categories
UNION ALL SELECT 'PRODUITS', COUNT(*) FROM produits
UNION ALL SELECT 'COMMANDES', COUNT(*) FROM commandes
UNION ALL SELECT 'LIGNES_COMMANDE', COUNT(*) FROM lignes_commande;
SELECT TO_CHAR(date_commande,'YYYY-MM') mois,COUNT(*) commandes
FROM commandes GROUP BY TO_CHAR(date_commande,'YYYY-MM') ORDER BY mois;
SELECT MIN(date_commande) date_min,MAX(date_commande) date_max FROM commandes;
SELECT statut,COUNT(*) commandes,ROUND(100*RATIO_TO_REPORT(COUNT(*)) OVER(),2) pct
FROM commandes GROUP BY statut ORDER BY statut;
WITH per_client AS (
    SELECT cl.client_id,COUNT(c.commande_id) n FROM clients cl LEFT JOIN commandes c ON c.client_id=cl.client_id GROUP BY cl.client_id
)
SELECT MIN(n) min_cmd,ROUND(AVG(n),2) avg_cmd,MAX(n) max_cmd,
       SUM(CASE WHEN n>=100 THEN 1 ELSE 0 END) gros_clients,
       SUM(CASE WHEN n<=20 THEN 1 ELSE 0 END) occasionnels
FROM per_client;
WITH product_sales AS (
    SELECT p.produit_id,NVL(SUM(l.quantite),0) q FROM produits p LEFT JOIN lignes_commande l ON l.produit_id=p.produit_id GROUP BY p.produit_id
), ranked AS (
    SELECT q,ROW_NUMBER() OVER(ORDER BY q DESC,produit_id) rn,COUNT(*) OVER() n FROM product_sales
)
SELECT ROUND(100*SUM(CASE WHEN rn<=TRUNC(n/5) THEN q ELSE 0 END)/NULLIF(SUM(q),0),2) top20_quantites_pct FROM ranked;
SELECT COUNT(*) commandes_hors_periode FROM commandes
WHERE date_commande<TIMESTAMP '2024-01-01 00:00:00' OR date_commande>=TIMESTAMP '2026-01-01 00:00:00';
SELECT COUNT(*) commandes_sans_3_lignes FROM (
    SELECT c.commande_id FROM commandes c LEFT JOIN lignes_commande l ON l.commande_id=c.commande_id
    GROUP BY c.commande_id HAVING COUNT(l.ligne_id)<>3
);
SELECT 'COMMANDES-CLIENTS' relation,COUNT(*) orphelins FROM commandes c LEFT JOIN clients cl ON c.client_id=cl.client_id WHERE cl.client_id IS NULL
UNION ALL SELECT 'PRODUITS-CATEGORIES',COUNT(*) FROM produits p LEFT JOIN categories ca ON p.categorie_id=ca.categorie_id WHERE ca.categorie_id IS NULL
UNION ALL SELECT 'LIGNES-COMMANDES',COUNT(*) FROM lignes_commande l LEFT JOIN commandes c ON l.commande_id=c.commande_id WHERE c.commande_id IS NULL
UNION ALL SELECT 'LIGNES-PRODUITS',COUNT(*) FROM lignes_commande l LEFT JOIN produits p ON l.produit_id=p.produit_id WHERE p.produit_id IS NULL;
SELECT COUNT(*) contraintes_non_validees FROM all_constraints WHERE owner='ECOM_OWNER' AND (status<>'ENABLED' OR validated<>'VALIDATED');
SELECT segment_type,segment_name,ROUND(bytes/1048576,2) mb FROM dba_segments
WHERE owner='ECOM_OWNER' ORDER BY segment_type,segment_name;
EXIT SUCCESS
