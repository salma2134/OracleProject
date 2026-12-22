-- Phase 2 preflight strictement en lecture seule; lancer SYSDBA puis vérifier ORCLPDB.
WHENEVER SQLERROR EXIT SQL.SQLCODE
WHENEVER OSERROR EXIT FAILURE
SET PAGESIZE 100 LINESIZE 220 FEEDBACK ON VERIFY OFF
SELECT banner FROM v$version WHERE banner LIKE 'Oracle Database%';
SELECT name, cdb, open_mode FROM v$database;
SELECT name, open_mode FROM v$pdbs WHERE name='ORCLPDB';
ALTER SESSION SET CONTAINER=ORCLPDB;
SELECT instance_name, host_name, version, status FROM v$instance;
SELECT name, display_value FROM v$parameter WHERE name IN ('db_create_file_dest','db_recovery_file_dest','db_recovery_file_dest_size');
SELECT log_mode FROM v$database;
SELECT tablespace_name, status, contents FROM dba_tablespaces ORDER BY 1;
SELECT owner, object_type, object_name FROM dba_objects WHERE owner IN ('ECOM_OWNER','ECOM_OPERATEUR','ECOM_REPORTING') ORDER BY 1,2,3;
SELECT tablespace_name, file_name, bytes/1024/1024 mb, autoextensible, maxbytes/1024/1024 max_mb FROM dba_data_files ORDER BY 1,2;

EXIT SUCCESS
