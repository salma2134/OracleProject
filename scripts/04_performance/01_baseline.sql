-- Baseline only. Run as SYSDBA; all tested application objects are ECOM_OWNER.
-- Existing PK/FK indexes retained. No new indexes are created here.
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
VARIABLE big_client NUMBER
VARIABLE typical_client NUMBER
VARIABLE old_exec NUMBER
VARIABLE old_us NUMBER
VARIABLE old_gets NUMBER
VARIABLE old_rows NUMBER
VARIABLE delta_ms NUMBER
VARIABLE delta_gets NUMBER
VARIABLE delta_rows NUMBER
SPOOL results/logs/performance/baseline_setup.log
PROMPT === Baseline preconditions and optimizer statistics ===
DECLARE n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM commandes;
    IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20202,'Unexpected base order count'); END IF;
    SELECT COUNT(*) INTO n FROM lignes_commande;
    IF n<>600000 THEN RAISE_APPLICATION_ERROR(-20203,'Unexpected base line count'); END IF;
    SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_OWNER';
    IF n<>11 THEN RAISE_APPLICATION_ERROR(-20204,'Expected 11 initial indexes; check optimization state'); END IF;
END;
/
SELECT SYSTIMESTAMP AS baseline_started FROM dual;
SELECT name,value FROM v$parameter WHERE name IN ('optimizer_features_enable','optimizer_mode','statistics_level','sga_target','pga_aggregate_target');
BEGIN
    DBMS_STATS.GATHER_SCHEMA_STATS(ownname=>'ECOM_OWNER',estimate_percent=>DBMS_STATS.AUTO_SAMPLE_SIZE,
        method_opt=>'FOR ALL COLUMNS SIZE AUTO',cascade=>TRUE,degree=>1);
END;
/
SELECT table_name,num_rows,last_analyzed FROM dba_tables WHERE owner='ECOM_OWNER' ORDER BY table_name;
SELECT index_name,table_name,status,num_rows FROM dba_indexes WHERE owner='ECOM_OWNER' ORDER BY index_name;
SPOOL OFF
PROMPT === Choose fixed representative client IDs for calendar year 2025 ===
BEGIN
    SELECT client_id INTO :big_client FROM (
        SELECT client_id,COUNT(*) n FROM commandes
        WHERE date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00'
        GROUP BY client_id ORDER BY n DESC,client_id
    ) WHERE ROWNUM=1;
    SELECT client_id INTO :typical_client FROM (
        SELECT client_id,COUNT(*) n FROM commandes
        WHERE date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00'
        GROUP BY client_id HAVING COUNT(*) BETWEEN 3 AND 10
        ORDER BY ABS(COUNT(*)-5),client_id
    ) WHERE ROWNUM=1;
END;
/
SPOOL results/logs/performance/baseline_parameters.log
PRINT big_client
PRINT typical_client
SELECT client_id,COUNT(*) commandes_2025 FROM commandes
WHERE client_id IN (:big_client,:typical_client)
AND date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00'
GROUP BY client_id ORDER BY client_id;
PROMPT R1: 2025-01-01 to 2026-01-01 (both clients)
PROMPT R2 short: 2025-07-01 to 2025-08-01 (peak month)
PROMPT R2 long: 2025-01-01 to 2026-01-01
PROMPT R3: 2025-10-01 to 2026-01-01
PROMPT One warm-up then five measurements; cache warm; no cache flush.
PROMPT Server cursor elapsed time (ms), logical reads (buffer gets), output rows.
SPOOL OFF
COLUMN csv FORMAT A150
SET HEADING OFF
SET PAGESIZE 0
SET FEEDBACK OFF
SPOOL results/logs/performance/baseline_metrics.csv
SELECT 'case,run,elapsed_ms,buffer_gets,rows_processed' AS csv FROM dual;
SPOOL OFF
COLUMN csv CLEAR
SET HEADING ON
SET PAGESIZE 100
SET FEEDBACK ON
BEGIN
    :id_client:=:big_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@@00_run_case.sql R1_GROS R1.sql ECOM_R1_BASE baseline
BEGIN
    :id_client:=:typical_client;
END;
/
@@00_run_case.sql R1_TYPIQUE R1.sql ECOM_R1_BASE baseline
BEGIN
    :id_client:=NULL; :date_debut:='2025-07-01'; :date_fin:='2025-08-01';
END;
/
@@00_run_case.sql R2_1_MOIS R2.sql ECOM_R2_BASE baseline
BEGIN
    :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@@00_run_case.sql R2_12_MOIS R2.sql ECOM_R2_BASE baseline
BEGIN
    :date_debut:='2025-10-01'; :date_fin:='2026-01-01';
END;
/
@@00_run_case.sql R3_3_MOIS R3.sql ECOM_R3_BASE baseline
PROMPT BASELINE_COMPLETE_25_MEASUREMENTS
EXIT SUCCESS
