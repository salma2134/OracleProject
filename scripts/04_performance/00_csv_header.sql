-- Helper: create the CSV file of one phase. Argument: phase label.
SET HEADING OFF
SET PAGESIZE 0
SET FEEDBACK OFF
SPOOL results/logs/performance/&1._metrics.csv
SELECT 'case,run,elapsed_ms,buffer_gets,rows_processed' FROM dual;
SPOOL OFF
SET HEADING ON
SET PAGESIZE 100
SET FEEDBACK ON
