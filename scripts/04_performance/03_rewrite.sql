-- Stage 2: same index, same data and parameters, change R1 SQL only.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET ECHO OFF
SET VERIFY OFF
SET DEFINE ON
SET SQLBLANKLINES ON
SET AUTOTRACE OFF
SET TIMING OFF
SET LINESIZE 240
SET PAGESIZE 100
SET TRIMSPOOL ON
SET FEEDBACK ON
ALTER SESSION SET CONTAINER=ORCLPDB;
ALTER SESSION SET CURRENT_SCHEMA=ECOM_OWNER;
ALTER SESSION SET NLS_CALENDAR='GREGORIAN';
ALTER SESSION SET NLS_DATE_FORMAT='YYYY-MM-DD HH24:MI:SS';
ALTER SESSION SET NLS_TIMESTAMP_FORMAT='YYYY-MM-DD HH24:MI:SS.FF3';
ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,';
ALTER SESSION DISABLE PARALLEL QUERY;
VARIABLE id_client NUMBER
VARIABLE date_debut VARCHAR2(10)
VARIABLE date_fin VARCHAR2(10)
VARIABLE old_exec NUMBER
VARIABLE old_us NUMBER
VARIABLE old_gets NUMBER
VARIABLE old_rows NUMBER
VARIABLE delta_ms NUMBER
VARIABLE delta_gets NUMBER
VARIABLE delta_rows NUMBER
SET SERVEROUTPUT ON
SPOOL results/logs/performance/rewrite_equivalence.log
@scripts/04_performance/00_choose_clients.sql
DECLARE
    n NUMBER;
    cols VARCHAR2(4000);
BEGIN
    SELECT COUNT(*) INTO n FROM commandes;
    IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20202,'Unexpected order count'); END IF;
    SELECT COUNT(*) INTO n FROM lignes_commande;
    IF n<>600000 THEN RAISE_APPLICATION_ERROR(-20203,'Unexpected order-line count'); END IF;
    SELECT COUNT(*) INTO n FROM clients;
    IF n<>20000 THEN RAISE_APPLICATION_ERROR(-20204,'Unexpected client count'); END IF;
    SELECT COUNT(*) INTO n FROM commandes WHERE client_id=:big_client
    AND date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00';
    IF n<20 THEN RAISE_APPLICATION_ERROR(-20205,'Big client baseline mismatch'); END IF;
    SELECT COUNT(*) INTO n FROM commandes WHERE client_id=:typical_client
    AND date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00';
    IF n<>5 THEN RAISE_APPLICATION_ERROR(-20206,'Typical client baseline mismatch'); END IF;
    SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_OWNER' AND index_name<>'IX_CMD_CLIENT_DATE_ID';
    IF n<>11 THEN RAISE_APPLICATION_ERROR(-20207,'Expected 11 original indexes'); END IF;
END;
/
DECLARE
    n NUMBER;
    cols VARCHAR2(4000);
BEGIN
    SELECT COUNT(*) INTO n FROM dba_indexes
    WHERE owner='ECOM_OWNER' AND index_name='IX_CMD_CLIENT_DATE_ID'
      AND table_owner='ECOM_OWNER' AND table_name='COMMANDES'
      AND status='VALID' AND visibility='VISIBLE' AND tablespace_name='TS_ECOM_INDEX'
      AND index_type='NORMAL' AND uniqueness='NONUNIQUE';
    SELECT LISTAGG(column_name||':'||descend,',') WITHIN GROUP (ORDER BY column_position)
    INTO cols FROM dba_ind_columns
    WHERE index_owner='ECOM_OWNER' AND index_name='IX_CMD_CLIENT_DATE_ID';
    IF n<>1 OR cols IS NULL OR cols<>'CLIENT_ID:ASC,DATE_COMMANDE:ASC,COMMANDE_ID:ASC' THEN
        RAISE_APPLICATION_ERROR(-20209,'New index missing or unexpected definition');
    END IF;
END;
/
DECLARE
    test_client NUMBER;
    diff1 NUMBER;
    diff2 NUMBER;
BEGIN
    FOR i IN 1..2 LOOP
        IF i=1 THEN test_client:=:big_client; ELSE test_client:=:typical_client; END IF;
        WITH original_q AS (
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R1_BASE*/
       c.commande_id, c.date_commande, c.statut,
       NVL(SUM(l.quantite*l.prix_unitaire),0) AS montant_total
FROM commandes c LEFT JOIN lignes_commande l ON l.commande_id=c.commande_id
WHERE c.client_id=test_client
  AND c.date_commande>=TO_TIMESTAMP('2025-01-01','YYYY-MM-DD')
  AND c.date_commande<TO_TIMESTAMP('2026-01-01','YYYY-MM-DD')
GROUP BY c.commande_id,c.date_commande,c.statut
ORDER BY c.date_commande DESC,c.commande_id DESC
FETCH FIRST 20 ROWS ONLY
        ), rewrite_q AS (
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R1_REWRITE*/
       c.commande_id, c.date_commande, c.statut,
       NVL(SUM(l.quantite*l.prix_unitaire),0) AS montant_total
FROM (
    SELECT commande_id,date_commande,statut
    FROM commandes
    WHERE client_id=test_client
      AND date_commande>=TO_TIMESTAMP('2025-01-01','YYYY-MM-DD')
      AND date_commande<TO_TIMESTAMP('2026-01-01','YYYY-MM-DD')
    ORDER BY date_commande DESC,commande_id DESC
    FETCH FIRST 20 ROWS ONLY
) c LEFT JOIN lignes_commande l ON l.commande_id=c.commande_id
GROUP BY c.commande_id,c.date_commande,c.statut
ORDER BY c.date_commande DESC,c.commande_id DESC
        ), only_original AS (
            SELECT * FROM original_q MINUS SELECT * FROM rewrite_q
        ), only_rewrite AS (
            SELECT * FROM rewrite_q MINUS SELECT * FROM original_q
        )
        SELECT (SELECT COUNT(*) FROM only_original),
               (SELECT COUNT(*) FROM only_rewrite)
        INTO diff1,diff2 FROM dual;
        DBMS_OUTPUT.PUT_LINE('CLIENT='||test_client||'; ORIGINAL_MINUS_REWRITE='||diff1||'; REWRITE_MINUS_ORIGINAL='||diff2);
        IF diff1<>0 OR diff2<>0 THEN
            RAISE_APPLICATION_ERROR(-20210,'Rewrite differs from original');
        END IF;
    END LOOP;
END;
/
PROMPT R1_DOUBLE_MINUS_PASS
SPOOL OFF
SET HEADING OFF
SET PAGESIZE 0
SET FEEDBACK OFF
SET TRIMSPOOL ON
SPOOL results/logs/performance/rewrite_metrics.csv
SELECT 'case,run,elapsed_ms,buffer_gets,rows_processed' FROM dual;
SPOOL OFF
SET HEADING ON
SET PAGESIZE 100
SET FEEDBACK ON
BEGIN
    :id_client:=:big_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_GROS R1_rewrite.sql ECOM_R1_REWRITE rewrite 20
BEGIN
    :id_client:=:typical_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_TYPIQUE R1_rewrite.sql ECOM_R1_REWRITE rewrite 5
PROMPT REWRITE_STAGE_COMPLETE_10_MEASUREMENTS
EXIT SUCCESS
