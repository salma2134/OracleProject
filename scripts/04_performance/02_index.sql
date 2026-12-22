-- Stage 1: one new composite index, original queries unchanged.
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
SPOOL results/logs/performance/index_setup.log
PROMPT === Verify baseline data before creating candidate index ===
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
DECLARE n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM dba_indexes
    WHERE owner='ECOM_OWNER' AND index_name='IX_CMD_CLIENT_DATE_ID';
    IF n=0 THEN
        EXECUTE IMMEDIATE 'CREATE INDEX ECOM_OWNER.IX_CMD_CLIENT_DATE_ID ON ECOM_OWNER.COMMANDES (client_id,date_commande,commande_id) TABLESPACE TS_ECOM_INDEX';
        DBMS_OUTPUT.PUT_LINE('INDEX_CREATED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('INDEX_ALREADY_EXISTS; validating its definition');
    END IF;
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
SELECT index_name,table_name,status,visibility,last_analyzed
FROM dba_indexes WHERE owner='ECOM_OWNER' ORDER BY index_name;
SELECT column_position,column_name,descend FROM dba_ind_columns
WHERE index_owner='ECOM_OWNER' AND index_name='IX_CMD_CLIENT_DATE_ID'
ORDER BY column_position;
SELECT segment_name,bytes,ROUND(bytes/1048576,3) AS allocated_mb
FROM dba_segments WHERE owner='ECOM_OWNER' AND segment_name='IX_CMD_CLIENT_DATE_ID';
SELECT table_name,num_rows,last_analyzed FROM dba_tables
WHERE owner='ECOM_OWNER' ORDER BY table_name;
SPOOL OFF
SET HEADING OFF
SET PAGESIZE 0
SET FEEDBACK OFF
SET TRIMSPOOL ON
SPOOL results/logs/performance/index_metrics.csv
SELECT 'case,run,elapsed_ms,buffer_gets,rows_processed' FROM dual;
SPOOL OFF
SET HEADING ON
SET PAGESIZE 100
SET FEEDBACK ON
BEGIN
    :id_client:=:big_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_GROS R1.sql ECOM_R1_BASE index 20
BEGIN
    :id_client:=:typical_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_TYPIQUE R1.sql ECOM_R1_BASE index 5
BEGIN
    :id_client:=NULL; :date_debut:='2025-07-01'; :date_fin:='2025-08-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R2_1_MOIS R2.sql ECOM_R2_BASE index 30
BEGIN
    :id_client:=NULL; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R2_12_MOIS R2.sql ECOM_R2_BASE index 360
BEGIN
    :id_client:=NULL; :date_debut:='2025-10-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R3_3_MOIS R3.sql ECOM_R3_BASE index 10
PROMPT INDEX_STAGE_COMPLETE_25_MEASUREMENTS
EXIT SUCCESS
