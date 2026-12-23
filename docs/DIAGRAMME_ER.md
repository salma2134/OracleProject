# Diagramme entité-relation

```mermaid
erDiagram
    CLIENTS ||--o{ COMMANDES : passe
    CATEGORIES ||--o{ PRODUITS : classe
    COMMANDES ||--|{ LIGNES_COMMANDE : contient
    PRODUITS ||--o{ LIGNES_COMMANDE : concerne
    CLIENTS {
        NUMBER client_id PK
        VARCHAR2 nom
        VARCHAR2 prenom
        VARCHAR2 email UK
        VARCHAR2 telephone
        VARCHAR2 adresse
        VARCHAR2 ville
        VARCHAR2 region
    }
    CATEGORIES {
        NUMBER categorie_id PK
        VARCHAR2 nom UK
        VARCHAR2 description
    }
    PRODUITS {
        NUMBER produit_id PK
        NUMBER categorie_id FK
        VARCHAR2 nom
        NUMBER prix_courant
        NUMBER stock
    }
    COMMANDES {
        NUMBER commande_id PK
        NUMBER client_id FK
        TIMESTAMP date_commande
        VARCHAR2 statut
    }
    LIGNES_COMMANDE {
        NUMBER ligne_id PK
        NUMBER commande_id FK
        NUMBER produit_id FK
        NUMBER quantite
        NUMBER prix_unitaire
    }
```
