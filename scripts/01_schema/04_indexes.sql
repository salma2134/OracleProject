-- Index initiaux: FK non couvertes par un index de tête; aucun index R1/R2/R3 expérimental.
WHENEVER SQLERROR EXIT SQL.SQLCODE
WHENEVER OSERROR EXIT FAILURE
SET ECHO ON FEEDBACK ON
ALTER SESSION SET CONTAINER=ORCLPDB;
ALTER SESSION SET CURRENT_SCHEMA=ECOM_OWNER;
DECLARE n NUMBER; BEGIN
 SELECT COUNT(*) INTO n FROM all_indexes WHERE owner='ECOM_OWNER' AND index_name='IX_PRODUITS_CATEGORIE'; IF n=0 THEN EXECUTE IMMEDIATE 'CREATE INDEX ix_produits_categorie ON produits(categorie_id) TABLESPACE TS_ECOM_INDEX'; END IF;
 SELECT COUNT(*) INTO n FROM all_indexes WHERE owner='ECOM_OWNER' AND index_name='IX_COMMANDES_CLIENT'; IF n=0 THEN EXECUTE IMMEDIATE 'CREATE INDEX ix_commandes_client ON commandes(client_id) TABLESPACE TS_ECOM_INDEX'; END IF;
 SELECT COUNT(*) INTO n FROM all_indexes WHERE owner='ECOM_OWNER' AND index_name='IX_LIGNES_PRODUIT'; IF n=0 THEN EXECUTE IMMEDIATE 'CREATE INDEX ix_lignes_produit ON lignes_commande(produit_id) TABLESPACE TS_ECOM_INDEX'; END IF;
END;
/
SELECT index_name,table_name, uniqueness,tablespace_name FROM all_indexes WHERE owner='ECOM_OWNER' ORDER BY table_name,index_name;
EXIT SUCCESS
