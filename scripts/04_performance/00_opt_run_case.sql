-- Helper: case name, query filename, cursor marker, phase label.
DEFINE case_name = &1
DEFINE query_file = &2
DEFINE marker = &3
DEFINE phase = &4
DEFINE expected_rows = &5
SET TERMOUT ON
SET FEEDBACK ON
SET HEADING ON
SET PAGESIZE 100
PROMPT === &phase : &case_name ===
SPOOL results/logs/performance/&phase._&case_name._result.log
PRINT id_client
PRINT date_debut
PRINT date_fin
PROMPT Warm-up execution (not measured)
@scripts/03_queries/&query_file
SPOOL OFF
@scripts/04_performance/00_opt_measure_once.sql 1
@scripts/04_performance/00_opt_measure_once.sql 2
@scripts/04_performance/00_opt_measure_once.sql 3
@scripts/04_performance/00_opt_measure_once.sql 4
@scripts/04_performance/00_opt_measure_once.sql 5
-- Retrieve the most recently active matching cursor after the fifth run.
COLUMN plan_id NEW_VALUE plan_id NOPRINT
COLUMN plan_child NEW_VALUE plan_child NOPRINT
SELECT sql_id AS plan_id,child_number AS plan_child
FROM v$sql
WHERE sql_text LIKE 'SELECT /*+ GATHER_PLAN_STATISTICS */ /*&marker*/%'
ORDER BY last_active_time DESC,child_number DESC FETCH FIRST 1 ROW ONLY;
SPOOL results/logs/performance/&phase._&case_name._plan.log
PROMPT SQL_ID=&plan_id CHILD=&plan_child
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&plan_id',&plan_child,'ALLSTATS LAST +PREDICATE'));
SPOOL OFF
COLUMN plan_id CLEAR
COLUMN plan_child CLEAR
PROMPT Completed &case_name : 5 measurements
