-- Vues reporting sans attribut client identifiant; exécuter ECOM_OWNER.
WHENEVER SQLERROR EXIT SQL.SQLCODE
WHENEVER OSERROR EXIT FAILURE
ALTER SESSION SET CONTAINER=ORCLPDB;
ALTER SESSION SET CURRENT_SCHEMA=ECOM_OWNER;
CREATE OR REPLACE VIEW v_reporting_commandes AS SELECT c.commande_id,c.client_id,c.date_commande,c.statut,l.produit_id,p.categorie_id,l.quantite,l.prix_unitaire FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id JOIN produits p ON p.produit_id=l.produit_id;
CREATE OR REPLACE VIEW v_reporting_produits AS SELECT p.produit_id,p.nom,p.categorie_id,ca.nom categorie, p.prix_courant FROM produits p JOIN categories ca ON ca.categorie_id=p.categorie_id;
EXIT SUCCESS
