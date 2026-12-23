-- R1 rewrite measured WITHOUT the composite index.
-- Run after 01_baseline.sql and before 02_index.sql: only the SQL text changes.
@scripts/04_performance/00_session.sql
DECLARE n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_OWNER' AND index_name='IX_CMD_CLIENT_DATE_ID';
    IF n<>0 THEN RAISE_APPLICATION_ERROR(-20220,'Composite index already present: this test must run before 02_index.sql'); END IF;
END;
/
@scripts/04_performance/00_choose_clients.sql
@scripts/04_performance/00_csv_header.sql rewrite_only
BEGIN
    :id_client:=:big_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_GROS R1_rewrite.sql ECOM_R1_REWRITE rewrite_only 20
BEGIN
    :id_client:=:typical_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_TYPIQUE R1_rewrite.sql ECOM_R1_REWRITE rewrite_only 5
PROMPT REWRITE_ONLY_COMPLETE_10_MEASUREMENTS
EXIT SUCCESS
