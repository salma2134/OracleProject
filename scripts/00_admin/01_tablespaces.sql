-- À exécuter dans ORCLPDB comme SYSDBA. Tailles initiales conservatrices; plafond 4G/2G.
-- Vérifier l'espace disque libre avant exécution. Aucun objet existant n'est modifié/supprimé.
WHENEVER SQLERROR EXIT SQL.SQLCODE
WHENEVER OSERROR EXIT FAILURE
SET ECHO OFF FEEDBACK ON VERIFY OFF SERVEROUTPUT ON
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE n NUMBER; d VARCHAR2(500);
BEGIN
 -- Dossier des fichiers de la PDB, deduit du fichier SYSTEM: aucun chemin a modifier.
 SELECT SUBSTR(file_name,1,INSTR(REPLACE(file_name,'\','/'),'/',-1)) INTO d FROM dba_data_files WHERE tablespace_name='SYSTEM' AND ROWNUM=1;
 SELECT COUNT(*) INTO n FROM dba_tablespaces WHERE tablespace_name='TS_ECOM_DATA';
 IF n=0 THEN EXECUTE IMMEDIATE 'CREATE TABLESPACE TS_ECOM_DATA DATAFILE '''||d||'ts_ecom_data01.dbf'' SIZE 256M AUTOEXTEND ON NEXT 64M MAXSIZE 4G';
 ELSE DBMS_OUTPUT.PUT_LINE('TS_ECOM_DATA existe: conservé sans modification.'); END IF;
 SELECT COUNT(*) INTO n FROM dba_tablespaces WHERE tablespace_name='TS_ECOM_INDEX';
 IF n=0 THEN EXECUTE IMMEDIATE 'CREATE TABLESPACE TS_ECOM_INDEX DATAFILE '''||d||'ts_ecom_index01.dbf'' SIZE 128M AUTOEXTEND ON NEXT 32M MAXSIZE 2G';
 ELSE DBMS_OUTPUT.PUT_LINE('TS_ECOM_INDEX existe: conservé sans modification.'); END IF;
END;
/
SELECT tablespace_name,status,contents FROM dba_tablespaces WHERE tablespace_name IN ('TS_ECOM_DATA','TS_ECOM_INDEX');
SELECT tablespace_name,file_name,bytes/1048576 initial_mb,autoextensible,maxbytes/1048576 max_mb FROM dba_data_files WHERE tablespace_name IN ('TS_ECOM_DATA','TS_ECOM_INDEX');
EXIT SUCCESS
