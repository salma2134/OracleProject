-- Targeted experiments for R2 and R3. One change at a time, compared with the "index" phase.
--   Phase r23_rewrite : rewritten SQL, no new index.
--   Phase r23_index   : original SQL + one covering index on COMMANDES.
-- The covering index is an experiment: it is dropped at the end.
@scripts/04_performance/00_session.sql
DECLARE n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_OWNER' AND index_name='IX_CMD_DATE_STATUT_ID';
    IF n<>0 THEN EXECUTE IMMEDIATE 'DROP INDEX ECOM_OWNER.IX_CMD_DATE_STATUT_ID'; END IF;
END;
/
SPOOL results/logs/performance/r2_r3_equivalence.log
PROMPT === Crossed MINUS: original versus rewrite ===
DECLARE
    a NUMBER; b NUMBER;
    d1 VARCHAR2(10); d2 VARCHAR2(10);
BEGIN
  FOR i IN 1..2 LOOP
    IF i=1 THEN d1:='2025-07-01'; d2:='2025-08-01'; ELSE d1:='2025-01-01'; d2:='2026-01-01'; END IF;
    WITH o AS (
      SELECT TRUNC(c.date_commande,'MM') mois,ca.categorie_id,ca.nom,SUM(l.quantite*l.prix_unitaire) m
      FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
      JOIN produits p ON p.produit_id=l.produit_id JOIN categories ca ON ca.categorie_id=p.categorie_id
      WHERE c.statut<>'ANNULEE' AND c.date_commande>=TO_TIMESTAMP(d1,'YYYY-MM-DD') AND c.date_commande<TO_TIMESTAMP(d2,'YYYY-MM-DD')
      GROUP BY TRUNC(c.date_commande,'MM'),ca.categorie_id,ca.nom
    ), r AS (
      SELECT v.mois,ca.categorie_id,ca.nom,SUM(v.montant) m
      FROM (SELECT TRUNC(c.date_commande,'MM') mois,l.produit_id,SUM(l.quantite*l.prix_unitaire) montant
            FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
            WHERE c.statut<>'ANNULEE' AND c.date_commande>=TO_TIMESTAMP(d1,'YYYY-MM-DD') AND c.date_commande<TO_TIMESTAMP(d2,'YYYY-MM-DD')
            GROUP BY TRUNC(c.date_commande,'MM'),l.produit_id) v
      JOIN produits p ON p.produit_id=v.produit_id JOIN categories ca ON ca.categorie_id=p.categorie_id
      GROUP BY v.mois,ca.categorie_id,ca.nom
    )
    SELECT (SELECT COUNT(*) FROM (SELECT * FROM o MINUS SELECT * FROM r)),
           (SELECT COUNT(*) FROM (SELECT * FROM r MINUS SELECT * FROM o)) INTO a,b FROM dual;
    DBMS_OUTPUT.PUT_LINE('R2 '||d1||' -> '||d2||'; ORIGINAL_MINUS_REWRITE='||a||'; REWRITE_MINUS_ORIGINAL='||b);
    IF a<>0 OR b<>0 THEN RAISE_APPLICATION_ERROR(-20222,'R2 rewrite differs'); END IF;
  END LOOP;
  WITH o AS (
    SELECT p.produit_id,p.nom,SUM(l.quantite) q
    FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id JOIN produits p ON p.produit_id=l.produit_id
    WHERE c.statut<>'ANNULEE' AND c.date_commande>=TIMESTAMP '2025-10-01 00:00:00' AND c.date_commande<TIMESTAMP '2026-01-01 00:00:00'
    GROUP BY p.produit_id,p.nom ORDER BY q DESC,p.produit_id FETCH FIRST 10 ROWS ONLY
  ), r AS (
    SELECT p.produit_id,p.nom,v.q
    FROM (SELECT l.produit_id,SUM(l.quantite) q
          FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
          WHERE c.statut<>'ANNULEE' AND c.date_commande>=TIMESTAMP '2025-10-01 00:00:00' AND c.date_commande<TIMESTAMP '2026-01-01 00:00:00'
          GROUP BY l.produit_id ORDER BY q DESC,l.produit_id FETCH FIRST 10 ROWS ONLY) v
    JOIN produits p ON p.produit_id=v.produit_id
  )
  SELECT (SELECT COUNT(*) FROM (SELECT * FROM o MINUS SELECT * FROM r)),
         (SELECT COUNT(*) FROM (SELECT * FROM r MINUS SELECT * FROM o)) INTO a,b FROM dual;
  DBMS_OUTPUT.PUT_LINE('R3 2025-10-01 -> 2026-01-01; ORIGINAL_MINUS_REWRITE='||a||'; REWRITE_MINUS_ORIGINAL='||b);
  IF a<>0 OR b<>0 THEN RAISE_APPLICATION_ERROR(-20223,'R3 rewrite differs'); END IF;
END;
/
PROMPT R2_R3_DOUBLE_MINUS_PASS
SPOOL OFF

PROMPT === Phase r23_rewrite ===
@scripts/04_performance/00_csv_header.sql r23_rewrite
EXEC :id_client:=NULL; :date_debut:='2025-07-01'; :date_fin:='2025-08-01';
@scripts/04_performance/00_opt_run_case.sql R2_1_MOIS R2_rewrite.sql ECOM_R2_REWRITE r23_rewrite 30
EXEC :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
@scripts/04_performance/00_opt_run_case.sql R2_12_MOIS R2_rewrite.sql ECOM_R2_REWRITE r23_rewrite 360
EXEC :date_debut:='2025-10-01'; :date_fin:='2026-01-01';
@scripts/04_performance/00_opt_run_case.sql R3_3_MOIS R3_rewrite.sql ECOM_R3_REWRITE r23_rewrite 10

PROMPT === Phase r23_index ===
-- Range column first (date), then STATUT and COMMANDE_ID so that COMMANDES is not read at all.
-- STATUT<>'ANNULEE' is an inequality: it can only filter, so it does not lead the index.
CREATE INDEX ECOM_OWNER.IX_CMD_DATE_STATUT_ID ON ECOM_OWNER.COMMANDES(date_commande,statut,commande_id) TABLESPACE TS_ECOM_INDEX;
@scripts/04_performance/00_csv_header.sql r23_index
EXEC :date_debut:='2025-07-01'; :date_fin:='2025-08-01';
@scripts/04_performance/00_opt_run_case.sql R2_1_MOIS R2.sql ECOM_R2_BASE r23_index 30
EXEC :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
@scripts/04_performance/00_opt_run_case.sql R2_12_MOIS R2.sql ECOM_R2_BASE r23_index 360
EXEC :date_debut:='2025-10-01'; :date_fin:='2026-01-01';
@scripts/04_performance/00_opt_run_case.sql R3_3_MOIS R3.sql ECOM_R3_BASE r23_index 10
SPOOL results/logs/performance/r23_index_size.log
SELECT 'IX_CMD_DATE_STATUT_ID_MIB='||TO_CHAR(bytes/1048576,'FM9990D000') AS index_size
FROM dba_segments WHERE owner='ECOM_OWNER' AND segment_name='IX_CMD_DATE_STATUT_ID';
SPOOL OFF
DROP INDEX ECOM_OWNER.IX_CMD_DATE_STATUT_ID;
PROMPT R2_R3_COMPLETE_30_MEASUREMENTS
EXIT SUCCESS
