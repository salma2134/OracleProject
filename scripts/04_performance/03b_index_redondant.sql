-- IX_COMMANDES_CLIENT(client_id) versus IX_CMD_CLIENT_DATE_ID(client_id,date_commande,commande_id).
-- The composite index starts with client_id. Make the old index invisible and measure R1 again.
-- An invisible index is still maintained by DML; the optimizer simply ignores it.
@scripts/04_performance/00_session.sql
DECLARE n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM dba_indexes WHERE owner='ECOM_OWNER'
      AND index_name IN ('IX_CMD_CLIENT_DATE_ID','IX_COMMANDES_CLIENT') AND status='VALID';
    IF n<>2 THEN RAISE_APPLICATION_ERROR(-20221,'Both client indexes are required for this test'); END IF;
END;
/
@scripts/04_performance/00_choose_clients.sql
ALTER INDEX ECOM_OWNER.IX_COMMANDES_CLIENT INVISIBLE;
@scripts/04_performance/00_csv_header.sql single_index
BEGIN
    :id_client:=:big_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_GROS R1_rewrite.sql ECOM_R1_REWRITE single_index 20
BEGIN
    :id_client:=:typical_client; :date_debut:='2025-01-01'; :date_fin:='2026-01-01';
END;
/
@scripts/04_performance/00_opt_run_case.sql R1_TYPIQUE R1_rewrite.sql ECOM_R1_REWRITE single_index 5
-- Back to the initial state: this script measures, it does not remove anything.
ALTER INDEX ECOM_OWNER.IX_COMMANDES_CLIENT VISIBLE;
PROMPT SINGLE_INDEX_COMPLETE_10_MEASUREMENTS
EXIT SUCCESS
