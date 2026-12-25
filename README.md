

# Oracle E-commerce

**Administration, optimisation et sécurité d'une base de données Oracle**

Projet de fin de module — Cycle ingénieur LSI, Faculté des Sciences et Techniques de Tanger, 2026–2027.

**Réalisé par :** AIT SIOUI SALMA et FIACH HAKIMA

![Oracle Database](https://img.shields.io/badge/Oracle%20Database-19c%20EE-C74634)
![SQL](https://img.shields.io/badge/SQL%20%2F%20PLSQL-Oracle-2F5570)
![Windows](https://img.shields.io/badge/Windows-PowerShell-0078D4)

## Présentation

Ce projet met en place la base de données d'une plateforme de commerce électronique. L'objectif n'est pas de développer une application web, mais d'administrer une base Oracle, de garantir l'intégrité des données, de contrôler les accès, de mesurer les performances et de démontrer la récupération après un incident.

Les expériences ont été réalisées sur Oracle 19c sous Windows le **22 décembre 2026**. Les modes de vérification et de tests des habilitations ont été exécutés à nouveau avec succès le **25 décembre 2026**.

| Indicateur | Résultat observé |
|---|---:|
| Clients | 20 000 |
| Produits | 5 000 |
| Commandes | 200 000 |
| Lignes de commande | 600 000 |
| Tests des contraintes | 10/10 |
| Gain de temps médian R1 (gros client) | 74,46 % |
| Temps du job d'import Data Pump | 5 s |

## 1. Architecture technique

Le projet utilise Oracle Database Enterprise Edition 19.3, une architecture multitenant avec la CDB `ORCL` et la PDB `ORCLPDB`, ainsi que SQL*Plus, Data Pump et PowerShell.

```mermaid
flowchart TB
    PS["PowerShell / SQL*Plus<br/>Exécution des scripts"] --> DB

    subgraph DB["Oracle 19c — CDB ORCL"]
        subgraph PDB["PDB ORCLPDB"]
            Owner["ECOM_OWNER<br/>Schéma métier"]
            Data["TS_ECOM_DATA<br/>Tables et données"]
            Idx["TS_ECOM_INDEX<br/>Index"]
            Operator["ECOM_OPERATEUR<br/>ROLE_OPERATEUR"]
            Reporting["ECOM_REPORTING<br/>ROLE_REPORTING"]
            Views["Vues de reporting"]
            Audit["Audit unifié"]
            Lab["Schémas de laboratoire<br/>Récupération, audit, benchmark"]

            Owner --> Data
            Owner --> Idx
            Operator -->|"Lecture et écritures limitées"| Owner
            Reporting -->|"Lecture uniquement"| Views
            Views --> Owner
            Owner --> Audit
        end
    end
    Owner -->|"Export Data Pump"| Dump["Sauvegarde logique T0"]
    Dump -->|"Import isolé"| Lab
```

Les objets de données et les index sont séparés pour mieux suivre l'espace de stockage. Les tests de récupération et de coût utilisent des schémas de laboratoire, afin de préserver le schéma métier.
## 2.ERD Diagramme
<img width="1305" height="651" alt="image" src="https://github.com/user-attachments/assets/748fb49e-5ec8-48a2-8610-e1095b372219" />


### Règles d'intégrité

* Chaque table possède une clé primaire ; les relations sont protégées par des clés étrangères.
* L'e-mail du client et le nom de catégorie sont uniques.
* Le couple `(commande_id, produit_id)` est unique dans `LIGNES_COMMANDE`.
* Les prix sont strictement positifs et le stock est positif ou nul.
* La quantité est un entier strictement positif ; le type `NUMBER` sans échelle et la contrainte avec `TRUNC` évitent l'arrondi silencieux d'une fraction.
* Le statut appartient à un ensemble de cinq valeurs : `EN_ATTENTE`, `PAYEE`, `EXPEDIEE`, `LIVREE`, `ANNULEE`.
* Chaque ligne conserve son prix historique ; le montant d'une commande est calculé par `SUM(quantite * prix_unitaire)`.

La cardinalité physique commande–ligne est 0..N (une FK seule n'impose pas un minimum). Le jeu de données généré et validé contient exactement trois lignes par commande.

Source : [DDL du schéma](scripts/01_schema/03_schema.sql) et [index initiaux](scripts/01_schema/04_indexes.sql).

## 3. Génération et validation des données

| Table | Nombre de lignes |
|---|---:|
| CLIENTS | 20 000 |
| CATEGORIES | 30 |
| PRODUITS | 5 000 |
| COMMANDES | 200 000 |
| LIGNES_COMMANDE | 600 000 |

Les données sont synthétiques et paramétrables. La génération emploie `ORA_HASH` et des graines fixes, dont `DBMS_RANDOM.SEED`.

Les contrôles de la base construite ont confirmé :

* 80,05 % des quantités vendues sont concentrées sur les 20 % de produits les plus populaires.
* Des pics d'activité apparaissent en juillet et décembre, sur 2024 et 2025.
* Le jeu contient 200 gros clients et 19 800 autres clients.
* 5,09 % des commandes sont annulées.
* Aucune commande hors de la période demandée, aucune commande sans trois lignes et aucune ligne orpheline pour les quatre relations.
* Les dix tests de contraintes ont réussi, dont le rejet des quantités fractionnaires.

Preuves : [validation des données](results/evidence_20261222/phase3/validation_donnees.log) et [tests du schéma](results/evidence_20261222/phase2/07_test_schema.log).

## 4. Administration et sécurité

### Stockage

| Tablespace | Taille initiale | Autoextend maximal | Quota ECOM_OWNER |
|---|---:|---:|---:|
| TS_ECOM_DATA | 256 Mio | 4 Gio | 1 500 Mio |
| TS_ECOM_INDEX | 128 Mio | 2 Gio | 500 Mio |

Après optimisation, les tables du schéma principal occupent 28,313 Mio et les index 54,938 Mio (espace alloué aux segments). L'index composite ajouté occupe 7 Mio.

### Matrice des habilitations

| Opération | Opérateur | Reporting |
|---|---|---|
| Lire les clients directement | Autorisé | Refusé |
| Consulter les données produits | Autorisé | Via les vues |
| Lire les commandes et leurs lignes | Autorisé | Via les vues |
| Créer une commande et ses lignes | Autorisé | Refusé |
| Changer le statut d'une commande | Autorisé | Refusé |
| Changer les prix | Refusé | Refusé |
| Supprimer une commande | Refusé | Refusé |
| Créer des objets | Refusé | Non attribué |

Le propriétaire `ECOM_OWNER` est verrouillé après configuration. Les utilisateurs de test disposent de `CREATE SESSION` et de rôles limités, sans privilège système `ANY`.

Le profil `PROFIL_APPLI` impose cinq échecs de connexion maximum, une durée de verrouillage d'un jour, une expiration de 90 jours et une fonction de vérification de la complexité du mot de passe.

### Mesures de sécurité démontrées

| Mesure | Preuve observée |
|---|---|
| Verrouillage du compte | `ORA-28000` après les échecs de connexion |
| Restrictions de l'opérateur | `ORA-01031` sur modification de prix, suppression et création de table |
| Confidentialité reporting | `ORA-00942` pour la lecture directe de CLIENTS et les écritures interdites testées |
| Audit unifié | Événements DELETE sur les commandes/lignes et UPDATE sur les prix retrouvés dans les traces |
| Coût de l'audit | 1 trace pour une insertion ensembliste de 10 000 lignes dans le laboratoire |
| Injection SQL | Démonstration isolée de la version vulnérable, puis correction par variable de liaison |

Seule la procédure de recherche corrigée est accessible à l'opérateur. La version vulnérable reste dans le laboratoire de démonstration. Les données identifiantes ne sont pas exposées via les vues de reporting.

Preuves : [journaux de sécurité](results/evidence_20261222/security/) et [scripts de sécurité](scripts/05_security/).

## 5. Sauvegarde et récupération après incident

La base fonctionne en mode `NOARCHIVELOG`. Le projet utilise donc une sauvegarde logique Data Pump cohérente à un SCN donné. RMAN et Flashback sont discutés comme alternatives dans le rapport, mais n'ont pas été exécutés.

```mermaid
flowchart LR
    A["T0 : ECOM_OWNER<br/>200 000 commandes"] --> B["Export Data Pump<br/>FLASHBACK_SCN"]
    B --> C["ECOM_RESTORE<br/>Copie de laboratoire"]
    C --> D["Activité après T0<br/>+3 commandes / +9 lignes"]
    D --> E["T1 : suppression simulée<br/>Novembre 2025 + COMMIT"]
    B --> F["Import dans<br/>ECOM_RECOVERED"]
    E --> G["Comparaison après incident"]
    F --> H["Contrôles : comptages,<br/>contraintes et totaux"]
    G --> H
```

La simulation supprime 5 045 commandes et 15 135 lignes dans la copie de laboratoire uniquement.

| Table | T0 | Avant incident T1 | Après incident | Restauré T0 |
|---|---:|---:|---:|---:|
| COMMANDES | 200 000 | 200 003 | 194 958 | 200 000 |
| LIGNES_COMMANDE | 600 000 | 600 009 | 584 874 | 600 000 |

**Résultats réels :**

* Job d'import Data Pump : **5 s**.
* Délai entre l'incident validé et la fin des contrôles : **3 min 31,853 s**.
* RPO, écart T1–T0 : **10 min 5,106 s**.
* Activité post-T0 non récupérée : **3 commandes, 9 lignes**, montant de 18 079,74.
* Montant total restauré : 1 844 934 660,33, identique à T0.
* 36 contraintes validées ; aucun orphelin ; agrégats mensuels concordants.
* Marqueur final : `RECOVERY_VALIDATION_PASS`.

Le temps de 5 secondes correspond uniquement au job d'import, et non à l'intégralité de la procédure de récupération.

Preuves : [journaux de récupération](results/evidence_20261222/recovery/).

## 6. Diagnostic et optimisation des requêtes

| Requête | Objectif |
|---|---|
| R1 | Les vingt commandes les plus récentes d'un client, avec montant et statut |
| R2 | Le chiffre des ventes par mois et catégorie, hors commandes annulées |
| R3 | Les dix produits les plus vendus en quantité, hors commandes annulées |

Les paramètres sont fixes et utilisent des variables de liaison. Les plans sont obtenus avec `DBMS_XPLAN.DISPLAY_CURSOR` et `ALLSTATS LAST`. Chaque cas est échauffé une fois, puis mesuré cinq fois sur cache chaud.

```mermaid
flowchart LR
    A["Collecte des statistiques<br/>DBMS_STATS"] --> B["Référence<br/>Plans et 5 mesures"]
    B --> C["Index composite<br/>Une seule modification"]
    C --> D["Réécriture R1<br/>Top 20 avant agrégation"]
    D --> E["Équivalence<br/>MINUS croisés"]
    E --> F["Comparaison<br/>Médianes et lectures"]
    C --> G["Coût en écriture<br/>10 000 insertions"]
    G --> F
```

### Comparaison des temps médians

Chaque cellule de mesure présente **temps en ms / lectures logiques (buffer gets)**.

| Cas | Lignes retournées | Référence | Index seul | Index + réécriture R1 |
|---|---:|---:|---:|---:|
| R1 — gros client | 20 | 0,881 / 59 | 1,106 / 615 | **0,225 / 72** |
| R1 — client typique | 5 | 0,220 / 18 | 0,215 / 18 | **0,134 / 18** |
| R2 — 1 mois | 30 | 140,997 / 3 181 | 146,772 / 3 181 | — |
| R2 — 12 mois | 360 | 282,742 / 3 181 | 307,597 / 3 181 | — |
| R3 — 3 mois | 10 | 136,953 / 3 173 | 141,042 / 3 173 | — |

L'index `IX_CMD_CLIENT_DATE_ID` est construit sur `(client_id, date_commande, commande_id)`.

L'index seul dégrade le temps médian de R1 pour le gros client de 25,54 %. La réécriture sélectionne d'abord les vingt dernières commandes, puis calcule leurs montants. Elle réduit le temps médian de **74,46 %** pour le gros client et de **39,09 %** pour le client typique, par rapport à l'état de référence. Les deux MINUS croisés confirment l'équivalence des résultats. Pour R2 et R3, aucun gain attribuable à l'index n'a été démontré.

### Coût en écriture de l'index

L'expérience compare deux tables de benchmark de commandes, avec et sans l'index, sur cinq lots de 10 000 insertions par variante. Les lots sont annulés.

| Variante | Temps médian | Lectures logiques médianes |
|---|---:|---:|
| Sans index composite | 19 ms | 978 |
| Avec index composite | 56 ms | 21 181 |

L'index ajoute 7 Mio et multiplie le temps médian d'insertion par environ 2,95. Il est conservé pour le gain observé de R1 réécrite, avec un compromis explicite sur les écritures. Les mesures très courtes restent sensibles à l'environnement ; elles ne sont pas des garanties de performance en production.

Preuves : [comparaison des mesures](results/evidence_20261222/performance/comparison_measured.csv), [coût d'écriture](results/evidence_20261222/performance/index_write_cost.csv), [plans d'exécution et mesures](results/evidence_20261222/performance/).

## 7. Installation et utilisation

### Prérequis

* Oracle Database 19c installé sous Windows ; outils SQL*Plus, expdp et impdp disponibles dans le même Oracle Home.
* Instance ORCL, listener actif, PDB ORCLPDB ouverte en READ WRITE.
* PowerShell 5.1 ou supérieur ; compte Windows disposant de l'authentification locale SYSDBA.
* Vérifier l'espace disque et les chemins des datafiles avant une reconstruction. Le projet de référence utilise `C:\APP\ORACLE\ORADATA\ORCL\ORCLPDB`.
* Vérifier le service Oracle et le port de l'alias dans `config/recovery_net` (localhost:1521 dans l'environnement testé).

Depuis la racine du dépôt, vérifier les services :

```powershell
Get-Service OracleServiceORCL
Get-Service OracleOraDB19Home1TNSListener
```

Le script maître [run_project.ps1](run_project.ps1) possède trois modes.

| Mode | Commande | État |
|---|---|---|
| Verify | `.\run_project.ps1 -Mode Verify` | Validé le 25/12/2026 |
| RoleTests | `.\run_project.ps1 -Mode RoleTests` | Validé le 25/12/2026 |
| BuildFresh | `.\run_project.ps1 -Mode BuildFresh -ConfirmFresh` | Validation intégrale sur PDB vierge à réaliser |

### Vérifier une base déjà construite

```powershell
.\run_project.ps1 -Mode Verify
.\run_project.ps1 -Mode RoleTests
```

`Verify` vérifie l'état final sans reconstruire ni modifier les données métier. `RoleTests` demande les mots de passe existants des comptes reporting et opérateur, exécute les tests autorisés/refusés puis la validation finale. Les opérations DML de test autorisées sont annulées.

Résultats réellement observés le 25 décembre 2026 sur Oracle 19c :

```text
FINAL_STATE_PASS
MASTER COMPLETED: Verify; 1 completed steps
REPORTING_ROLE_PASS
OPERATOR_ROLE_PASS
FINAL_STATE_PASS
MASTER COMPLETED: RoleTests; 3 completed steps
```

### Reconstruction sur un environnement neuf

> **Attention : ne pas lancer ce mode sur la base existante.** Utiliser une installation isolée disposant d'une PDB vide, des chemins de stockage et de l'alias réseau adaptés. Le garde-fou refuse une PDB où les principaux comptes, rôles ou le directory du projet existent déjà ; il ne constitue pas un inventaire exhaustif de tous les objets possibles.

```powershell
.\run_project.ps1 -Mode BuildFresh -ConfirmFresh
```

```mermaid
flowchart TD
    A["Garde-fou et environnement"] --> B["Tablespaces, comptes et schéma"]
    B --> C["Génération et tests d'intégrité"]
    C --> D["Sauvegarde et récupération"]
    D --> E["Mesures et optimisation"]
    E --> F["Sécurité et tests des comptes"]
    F --> G["Validation finale"]
```

Le script original s'arrête en cas d'erreur détectée et conserve ses journaux. Il nécessite encore des saisies interactives pour les mots de passe. L'enchaînement complet depuis une seconde base vierge ainsi que la reconstruction sans intervention manuelle restent à valider. La durée complète du chargement initial n'a pas été archivée de manière exploitable ; aucune durée inventée n'est annoncée.

Ne jamais insérer de mots de passe réels dans les scripts, les logs ou les commits. Les dumps Data Pump et datafiles ne sont pas livrés dans le dépôt.

## 8. Organisation du dépôt

```text
Oracle-Ecommerce/
├── config/                 # Configuration réseau
├── docs/                   # Modèle, dictionnaire et diagramme
├── scripts/
│   ├── 00_admin/           # Environnement, stockage et comptes
│   ├── 01_schema/          # Tables, contraintes, index et droits
│   ├── 02_data/            # Génération et contrôles des données
│   ├── 03_queries/         # R1, R2, R3 et réécriture
│   ├── 04_performance/     # Baseline, index, mesures et coût
│   ├── 05_security/        # Profils, audit, confidentialité et injection
│   ├── 06_backup_recovery/ # Data Pump, incident et restauration
│   └── 07_tests/           # Intégrité, rôles et validation finale
├── results/
│   ├── evidence_20261222/  # Preuves historiques des expériences
│   └── logs/               # Journaux créés lors de nouveaux lancements
├── compare_performance.ps1
├── run_project.ps1
├── SUJET_PROJET.pdf
└── README.md
```

Le dépôt final est accompagné du rapport technique et des annexes. Les journaux du 25 décembre doivent être conservés séparément des preuves du 22 décembre ; le dossier `results/evidence_20261222` reste intact. Les nouvelles exécutions ne doivent pas être présentées comme des mesures historiques.

## 9. Bilan et limites

* Le modèle, le chargement, les opérations d'administration, les expériences de récupération, d'optimisation et de sécurité ont fait l'objet d'exécutions réelles sur Oracle 19c.
* Les modes Verify et RoleTests du script maître original sont validés. BuildFresh reste à tester intégralement dans un environnement vierge distinct ; l'automatisation sans saisie reste à compléter.
* Les mesures de performance sont spécifiques à notre machine et à notre jeu de données synthétiques.
* Data Pump restaure l'état logique du schéma à T0 ; il ne remplace pas une stratégie de sauvegarde physique et de récupération à un instant précis.


Des outils d'IA générative, notamment ChatGPT , ont aidé à structurer les scripts, corriger les erreurs.
