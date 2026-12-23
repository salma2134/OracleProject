# Dictionnaire des données

Types et règles du DDL réellement exécuté (`scripts/01_schema/03_schema.sql`); contraintes détaillées dans MODELE_RELATIONNEL.md. Les champs facultatifs peuvent être NULL sauf mention NOT NULL.

| Table.colonne | Type | Null? / défaut | Règle / classification |
|---|---|---|---|
| CLIENTS.client_id | NUMBER(10) | non | PK, identité numérique |
| CLIENTS.nom, prenom | VARCHAR2(100) | nom non | Données identifiantes |
| CLIENTS.email | VARCHAR2(254) | non | UNIQUE, identifiant personnel |
| CLIENTS.telephone | VARCHAR2(30) | oui | Personnel |
| CLIENTS.adresse, ville, region | VARCHAR2(300/100/80) | oui | Personnel/localisation |
| CATEGORIES.categorie_id | NUMBER(10) | non | PK |
| CATEGORIES.nom | VARCHAR2(100) | non | UNIQUE |
| CATEGORIES.description | VARCHAR2(500) | oui | Description |
| PRODUITS.produit_id | NUMBER(10) | non | PK |
| PRODUITS.categorie_id | NUMBER(10) | non | FK CATEGORIES |
| PRODUITS.nom | VARCHAR2(150) | non | Libellé |
| PRODUITS.prix_courant | NUMBER(12,2) | non | CHECK > 0 |
| PRODUITS.stock | NUMBER(10) | non / 0 | CHECK >= 0 |
| COMMANDES.commande_id | NUMBER(12) | non | PK |
| COMMANDES.client_id | NUMBER(10) | non | FK CLIENTS |
| COMMANDES.date_commande | TIMESTAMP | non | Intervalle requis 2024-01-01 à 2026-01-01 exclu pour synthèse |
| COMMANDES.statut | VARCHAR2(20) | EN_ATTENTE | CHECK domaine imposé |
| LIGNES_COMMANDE.ligne_id | NUMBER(12) | non | PK |
| LIGNES_COMMANDE.commande_id | NUMBER(12) | non | FK COMMANDES; UNIQUE avec produit_id |
| LIGNES_COMMANDE.produit_id | NUMBER(10) | non | FK PRODUITS; UNIQUE avec commande_id |
| LIGNES_COMMANDE.quantite | NUMBER | non | Entier entre 1 et 9999999999 |
| LIGNES_COMMANDE.prix_unitaire | NUMBER(12,2) | non | Prix historique strictement positif |

Règles de somme: montant commande = somme quantité × prix unitaire; pas de colonne redondante. Reporting exposé via vues minimisant les attributs client.
