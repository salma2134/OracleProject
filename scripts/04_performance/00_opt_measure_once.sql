-- Helper, invoked by 00_run_case.sql, not as a standalone script.
-- Argument: run number. Named variables are set by the caller.
SET TERMOUT OFF
SET FEEDBACK OFF
BEGIN
    SELECT NVL(SUM(executions),0),NVL(SUM(elapsed_time),0),
           NVL(SUM(buffer_gets),0),NVL(SUM(rows_processed),0)
    INTO :old_exec,:old_us,:old_gets,:old_rows
    FROM v$sql
    WHERE sql_text LIKE 'SELECT /*+ GATHER_PLAN_STATISTICS */ /*&marker*/%';
END;
/
@scripts/03_queries/&query_file
DECLARE
    e NUMBER; u NUMBER; g NUMBER; r NUMBER;
BEGIN
    SELECT NVL(SUM(executions),0),NVL(SUM(elapsed_time),0),
           NVL(SUM(buffer_gets),0),NVL(SUM(rows_processed),0)
    INTO e,u,g,r
    FROM v$sql
    WHERE sql_text LIKE 'SELECT /*+ GATHER_PLAN_STATISTICS */ /*&marker*/%';
    IF e-:old_exec<>1 OR u<:old_us OR g<:old_gets OR r<:old_rows THEN
        RAISE_APPLICATION_ERROR(-20201,'Invalid V$SQL delta for &case_name run &1');
    END IF;
    :delta_ms:=(u-:old_us)/1000;
    :delta_gets:=g-:old_gets;
    :delta_rows:=r-:old_rows;
    IF :delta_rows <> &expected_rows THEN
        RAISE_APPLICATION_ERROR(-20208,'Unexpected row count for &case_name run &1');
    END IF;
END;
/
SET PAGESIZE 0
SET HEADING OFF
SET TRIMSPOOL ON
SPOOL results/logs/performance/&phase._metrics.csv APPEND
SELECT '&case_name,&1,'||
       TO_CHAR(:delta_ms,'FM999999999999990D000','NLS_NUMERIC_CHARACTERS=''.,''')||','||
       TO_CHAR(:delta_gets,'FM999999999999990')||','||
       TO_CHAR(:delta_rows,'FM999999999999990')
FROM dual;
SPOOL OFF
SET HEADING ON
SET PAGESIZE 100
SET FEEDBACK ON
SET TERMOUT ON
PROMPT Measured &case_name run &1
