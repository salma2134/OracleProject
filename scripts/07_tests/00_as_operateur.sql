-- Lance un script sous ECOM_OPERATEUR avec le mot de passe genere localement.
-- Exemple: sqlplus /nolog "@scripts/07_tests/00_as_operateur.sql" scripts/07_tests/09_operator_role.sql
WHENEVER SQLERROR EXIT FAILURE
WHENEVER OSERROR EXIT FAILURE
SET ECHO OFF
SET VERIFY OFF
DEFINE as_script = &1
@config/secrets_local.sql
CONNECT ECOM_OPERATEUR/"&operator_pw"@ECOM_PDB
@&as_script
EXIT FAILURE
