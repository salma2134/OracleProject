-- Informations lues par le script maitre: une ligne CLE=VALEUR par information.
WHENEVER SQLERROR EXIT SQL.SQLCODE
SET HEADING OFF
SET FEEDBACK OFF
SET PAGESIZE 0
SET LINESIZE 400
SET TRIMOUT ON
SELECT 'INFO_BANNER='||banner FROM v$version WHERE banner LIKE 'Oracle%Database%' AND ROWNUM=1;
SELECT 'INFO_VERSION='||version_full FROM v$instance;
SELECT 'INFO_CDB='||cdb||';'||log_mode FROM v$database;
SELECT 'INFO_PDB='||name||';'||open_mode FROM v$pdbs WHERE name='ORCLPDB';
SELECT 'INFO_SGA='||ROUND(SUM(value)/1048576) FROM v$sga;
SELECT 'INFO_PGA='||ROUND(value/1048576) FROM v$parameter WHERE name='pga_aggregate_target';
SELECT 'INFO_SERVICE='||s.name FROM v$services s JOIN v$pdbs p ON p.con_id=s.con_id WHERE p.name='ORCLPDB' AND (LOWER(s.name)='orclpdb' OR LOWER(s.name) LIKE 'orclpdb.%') AND ROWNUM=1;
SELECT 'INFO_LISTENER='||value FROM v$listener_network WHERE type='LISTENER' AND ROWNUM=1;
SELECT 'INFO_AUDIT='||(SELECT UPPER(value) FROM v$parameter WHERE name='audit_trail')||';'||(SELECT value FROM v$option WHERE parameter='Unified Auditing') FROM dual;
EXIT SUCCESS
