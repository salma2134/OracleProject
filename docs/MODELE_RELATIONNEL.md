# Modèle relationnel

Conception conforme aux règles imposées; les tailles VARCHAR2 sont des choix initiaux à valider avec le binôme. Montant commande dérivé des lignes, sans stockage redondant.

| Table | Attributs (type Oracle 19c) | Contraintes et rôle |
|---|---|---|
| CLIENTS | client_id NUMBER(10); nom VARCHAR2(100); prenom VARCHAR2(100); email VARCHAR2(254); telephone VARCHAR2(30); adresse VARCHAR2(300); ville VARCHAR2(100); region VARCHAR2(80); date_creation DATE DEFAULT SYSDATE | PK client_id; email NOT NULL UNIQUE; nom NOT NULL; données personnelles identifiantes email/téléphone/adresse/nom. Un client passe 0..N commandes. |
| CATEGORIES | categorie_id NUMBER(10); nom VARCHAR2(100); description VARCHAR2(500) | PK; nom NOT NULL UNIQUE. Une catégorie classe 0..N produits. |
| PRODUITS | produit_id NUMBER(10); categorie_id NUMBER(10); nom VARCHAR2(150); description VARCHAR2(1000); prix_courant NUMBER(12,2); actif CHAR(1) DEFAULT 'O' | PK; FK vers CATEGORIES; prix NOT NULL CHECK >0; actif CHECK O/N; nom NOT NULL. Un produit appartient à une catégorie et apparaît dans 0..N lignes. |
| COMMANDES | commande_id NUMBER(12); client_id NUMBER(10); date_commande TIMESTAMP NOT NULL; statut VARCHAR2(20) DEFAULT 'EN_ATTENTE' NOT NULL | PK; FK vers CLIENTS; CHECK statut dans EN_ATTENTE/PAYEE/EXPEDIEE/LIVREE/ANNULEE. Une commande appartient à un client et possède 1..N lignes (contrôle applicatif/validation; FK seule ne garantit pas minimum). |
| LIGNES_COMMANDE | commande_id NUMBER(12); produit_id NUMBER(10); quantite NUMBER(10); prix_unitaire NUMBER(12,2) | PK composite (commande_id, produit_id), garantit produit unique par commande; FK commande et produit; quantite NOT NULL CHECK >0; prix_unitaire NOT NULL CHECK >0. Prix historique indépendant du prix courant. |

## Cardinalités
CLIENTS 1 — 0..N COMMANDES; COMMANDES 1 — 1..N LIGNES_COMMANDE; PRODUITS 1 — 0..N LIGNES_COMMANDE; CATEGORIES 1 — 0..N PRODUITS. La relation commande-produit est N:N matérialisée par LIGNES_COMMANDE.

## Index
PK et UNIQUE nécessitent des index Oracle pour l’intégrité. La PK composite des lignes commence par commande_id et sert les jointures/accès par commande; FK produit_id et client_id/categorie_id peuvent nécessiter index dédiés pour les requêtes/suppressions, à justifier et mesurer. Aucun index de performance R1/R2/R3 n’est créé dans l’état de référence. L’index composite d’expérience est ajouté ensuite dans un état isolé.

Les montants sont SUM(quantite * prix_unitaire), filtrés et agrégés au besoin; cela évite trigger ou anomalie de synchronisation. Les décimales monétaires sont NUMBER, jamais FLOAT.
