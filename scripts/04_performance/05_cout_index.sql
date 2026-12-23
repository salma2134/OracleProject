WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 100
SET TRIMSPOOL ON
SET SQLBLANKLINES ON
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,';
ALTER SESSION DISABLE PARALLEL DML;
ALTER SESSION DISABLE PARALLEL QUERY;
ALTER SESSION SET CURRENT_SCHEMA=ECOM_INDEX_BENCH;
-- Only the test schema is written. Both copies retain their PK and client FK index.
-- One warmup per copy, five measured 10,000-row insertions per copy.
-- Every trial rolls back. Elapsed time excludes commit/rollback.
DECLARE
 n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM ORDERS_A;
 IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20241,'A count mismatch'); END IF;
 SELECT COUNT(*) INTO n FROM ORDERS_B;
 IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20242,'B count mismatch'); END IF;
 SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_INDEX_BENCH' AND table_name='ORDERS_A' AND status='VALID';
 IF n<>2 THEN RAISE_APPLICATION_ERROR(-20243,'Expected 2 indexes on A'); END IF;
 SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_INDEX_BENCH' AND table_name='ORDERS_B' AND status='VALID';
 IF n<>3 THEN RAISE_APPLICATION_ERROR(-20244,'Expected 3 indexes on B'); END IF;
 SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_INDEX_BENCH' AND table_name='ORDERS_B' AND index_name='IX_BENCH_COMPOSITE_B';
 IF n<>1 THEN RAISE_APPLICATION_ERROR(-20245,'Composite index missing'); END IF;
 SELECT COUNT(*) INTO n FROM (
 SELECT commande_id,client_id,date_commande,statut FROM ORDERS_A
 MINUS SELECT commande_id,client_id,date_commande,statut FROM ORDERS_B
 );
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20246,'Clone data mismatch'); END IF;
END;
/
VARIABLE cost_csv VARCHAR2(4000)
DECLARE
 csv_data VARCHAR2(4000);
 TYPE nums IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
 TYPE dates IS TABLE OF TIMESTAMP INDEX BY PLS_INTEGER;
 TYPE texts IS TABLE OF VARCHAR2(20) INDEX BY PLS_INTEGER;
 ids nums;
 clients nums;
 dts dates;
 states texts;
 max_id NUMBER;
 n NUMBER;
 PROCEDURE snapshot(g OUT NUMBER, r OUT NUMBER) IS
 BEGIN
   SELECT MAX(CASE WHEN sn.name='session logical reads' THEN s.value END),
          MAX(CASE WHEN sn.name='redo size' THEN s.value END)
   INTO g,r
   FROM v$mystat s JOIN v$statname sn ON sn.statistic#=s.statistic#
   WHERE sn.name IN ('session logical reads','redo size');
 END;
 PROCEDURE trial(which_table VARCHAR2, run_no PLS_INTEGER) IS
   t0 TIMESTAMP WITH TIME ZONE;
   t1 TIMESTAMP WITH TIME ZONE;
   dt INTERVAL DAY(9) TO SECOND(9);
   ms NUMBER;
   g0 NUMBER; g1 NUMBER; r0 NUMBER; r1 NUMBER; affected NUMBER;
 BEGIN
   snapshot(g0,r0);
   t0:=SYSTIMESTAMP;
   IF which_table='WITHOUT_COMPOSITE' THEN
     FORALL j IN 1..ids.COUNT
       INSERT INTO ORDERS_A(commande_id,client_id,date_commande,statut)
       VALUES(ids(j),clients(j),dts(j),states(j));
   ELSIF which_table='COMPOSITE_ONLY' THEN
     FORALL j IN 1..ids.COUNT
       INSERT INTO ORDERS_C(commande_id,client_id,date_commande,statut)
       VALUES(ids(j),clients(j),dts(j),states(j));
   ELSE
     FORALL j IN 1..ids.COUNT
       INSERT INTO ORDERS_B(commande_id,client_id,date_commande,statut)
       VALUES(ids(j),clients(j),dts(j),states(j));
   END IF;
   affected:=SQL%ROWCOUNT;
   t1:=SYSTIMESTAMP;
   snapshot(g1,r1);
   dt:=t1-t0;
   ms:=1000*(EXTRACT(DAY FROM dt)*86400+EXTRACT(HOUR FROM dt)*3600+
       EXTRACT(MINUTE FROM dt)*60+EXTRACT(SECOND FROM dt));
   ROLLBACK;
   IF affected<>10000 OR g0 IS NULL OR r0 IS NULL OR g1<g0 OR r1<r0 THEN
      RAISE_APPLICATION_ERROR(-20247,'Unexpected DML count or counters');
   END IF;
   IF run_no>0 THEN
     csv_data:=csv_data||'|'||which_table||','||run_no||','||affected||','||
       TO_CHAR(ms,'FM999999999990D000','NLS_NUMERIC_CHARACTERS=''.,''')||','||
       TO_CHAR(g1-g0,'FM999999999999990')||','||TO_CHAR(r1-r0,'FM999999999999990');
   END IF;
 EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
 END;
BEGIN
 SELECT MAX(commande_id) INTO max_id FROM ORDERS_A;
 SELECT max_id+ROW_NUMBER() OVER (ORDER BY commande_id),client_id,date_commande,statut
 BULK COLLECT INTO ids,clients,dts,states
 FROM (SELECT commande_id,client_id,date_commande,statut FROM ORDERS_A ORDER BY commande_id FETCH FIRST 10000 ROWS ONLY)
 ORDER BY commande_id;
 IF ids.COUNT<>10000 THEN RAISE_APPLICATION_ERROR(-20248,'Bad workload'); END IF;
 trial('WITHOUT_COMPOSITE',0);
 trial('WITH_COMPOSITE',0);
 trial('COMPOSITE_ONLY',0);
 csv_data:='variant,run,inserted_rows,elapsed_ms,logical_reads,redo_bytes';
 FOR i IN 1..5 LOOP
    IF MOD(i,2)=1 THEN
      trial('WITHOUT_COMPOSITE',i); trial('WITH_COMPOSITE',i); trial('COMPOSITE_ONLY',i);
    ELSE
      trial('COMPOSITE_ONLY',i); trial('WITH_COMPOSITE',i); trial('WITHOUT_COMPOSITE',i);
    END IF;
 END LOOP;
 SELECT COUNT(*) INTO n FROM ORDERS_A;
 IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20249,'A rollback mismatch'); END IF;
 SELECT COUNT(*) INTO n FROM ORDERS_B;
 IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20250,'B rollback mismatch'); END IF;
 SELECT COUNT(*) INTO n FROM ORDERS_C;
 IF n<>200000 THEN RAISE_APPLICATION_ERROR(-20252,'C rollback mismatch'); END IF;
 IF REGEXP_COUNT(csv_data,'[|]')<>15 THEN
    RAISE_APPLICATION_ERROR(-20251,'Expected exactly fifteen exported measurements');
 END IF;
 :cost_csv:=csv_data;
END;
/
-- Export with an ordinary SELECT, independently of DBMS_OUTPUT.
SET FEEDBACK OFF
SET HEADING OFF
SET PAGESIZE 0
SET TRIMSPOOL ON
COLUMN csv_line FORMAT A180
SPOOL results/logs/performance/index_write_cost.csv REPLACE
SELECT REGEXP_SUBSTR(:cost_csv,'[^|]+',1,LEVEL) AS csv_line
FROM dual CONNECT BY LEVEL <= 16;
SPOOL OFF
COLUMN csv_line CLEAR
SET FEEDBACK ON
SET HEADING ON
SET PAGESIZE 100
SPOOL results/logs/performance/final_storage.log
PROMPT === Main application storage after optimisation ===
COLUMN segment_name FORMAT A30
COLUMN segment_type FORMAT A18
COLUMN tablespace_name FORMAT A20
SELECT segment_name,segment_type,tablespace_name,bytes,ROUND(bytes/1048576,3) AS allocated_mib
FROM dba_segments
WHERE owner='ECOM_OWNER' AND segment_type IN ('TABLE','INDEX')
ORDER BY segment_type,segment_name;
SELECT segment_type,SUM(bytes) AS bytes,ROUND(SUM(bytes)/1048576,3) AS total_mib
FROM dba_segments WHERE owner='ECOM_OWNER' AND segment_type IN ('TABLE','INDEX')
GROUP BY segment_type ORDER BY segment_type;
SELECT 'MAIN_ORDERS' AS object_name,COUNT(*) AS total FROM ECOM_OWNER.COMMANDES
UNION ALL SELECT 'MAIN_LINES',COUNT(*) FROM ECOM_OWNER.LIGNES_COMMANDE
UNION ALL SELECT 'BENCH_WITHOUT',COUNT(*) FROM ORDERS_A
UNION ALL SELECT 'BENCH_WITH',COUNT(*) FROM ORDERS_B;
PROMPT COST_BENCHMARK_PASS_15_MEASUREMENTS
SPOOL OFF
EXIT SUCCESS
