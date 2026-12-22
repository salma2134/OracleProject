-- Contrôles de grants; exécuter SYSDBA en ORCLPDB après attribution des rôles.
WHENEVER SQLERROR EXIT SQL.SQLCODE
WHENEVER OSERROR EXIT FAILURE
ALTER SESSION SET CONTAINER=ORCLPDB;
SELECT grantee, granted_role FROM dba_role_privs WHERE grantee IN ('ECOM_OPERATEUR','ECOM_REPORTING') ORDER BY 1,2;
SELECT grantee,owner,table_name,privilege,grantable FROM dba_tab_privs WHERE grantee IN ('ROLE_OPERATEUR','ROLE_REPORTING') ORDER BY 1,2,3,4;
SELECT username,tablespace_name,max_bytes/1048576 quota_mb FROM dba_ts_quotas WHERE username='ECOM_OWNER';
-- Tester les actions positives/négatives en se connectant réellement comme chaque utilisateur.
-- Reporting doit lire V_REPORTING_COMMANDES et échouer sur ECOM_OWNER.CLIENTS et tout DML.
-- Opérateur doit lire CLIENTS/PRODUITS, insérer commande/ligne, changer statut;
-- UPDATE prix, DELETE commande et CREATE TABLE doivent produire un refus Oracle.
EXIT SUCCESS
