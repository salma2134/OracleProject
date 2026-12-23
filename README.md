# Oracle E-commerce — Administration, optimisation et sécurité

Projet LSI sur Oracle Database Enterprise Edition 19c (19.3.0.0.0), Windows natif.
CDB ORCL, PDB ORCLPDB, SID ORCL, service ORCLPDB sur localhost:1521.


## ERD Diagram

<img width="653" height="326" alt="image" src="https://github.com/user-attachments/assets/cbf36a80-ba02-4db6-9f90-8135ec9c3e1b" />

## Lancer tout le projet

1. Copier ce dossier sur le PC où Oracle est installé, par exemple `C:\projet_oracle`.
2. Double-cliquer sur `LANCER_TOUT.bat`, puis taper `OUI`.
3. Attendre le message `TERMINE : MASTER COMPLETED: Rebuild`. Aucune autre saisie n'est demandée.

En PowerShell, la commande équivalente est `.\run_project.ps1 -Mode Rebuild`.

**Attention : ce mode supprime puis recrée les objets du projet** (comptes `ECOM_*`,
rôles, profil, politiques d'audit et tablespaces `TS_ECOM_*`) dans ORCLPDB. Si le
schéma existe déjà, une sauvegarde Data Pump `ECOM_AVANT_<date>.dmp` est faite avant,
dans `DATA_PUMP_DIR`. En cas d'échec de cette sauvegarde, rien n'est supprimé.

Résultats :

- `results/logs` : tous les journaux, plans et mesures du lancement ;
- `results/logs/durees.csv` : durée de chaque étape, dont le chargement ;
- `CORRECTIONS_RAPPORT.html` : chiffres et phrases à mettre à jour dans le rapport ;
- `config/secrets_local.sql` : mots de passe générés pour les comptes de test (exclu du dépôt).

Le lancement est rejouable : après une erreur, corriger puis relancer la même commande.

## Prérequis

- Oracle 19c démarré (instance et listener), PDB `ORCLPDB` ouverte en READ WRITE.
- SQL*Plus, expdp et impdp dans le même Oracle Home, sur la machine du serveur.
- Compte Windows membre du groupe ORA_DBA ; PowerShell 5.1 ou supérieur.
- Audit actif (`audit_trail` différent de `NONE`), valeur habituelle d'une installation standard.

Oracle Home et SID sont détectés à partir du service Windows. En cas d'échec :
`.\run_project.ps1 -Mode Rebuild -OracleHome 'C:\chemin\dbhome_1' -OracleSid ORCL`.

## Autres modes

| Commande | Effet |
|---|---|
| `.\run_project.ps1 -Mode Verify` | Contrôle de l'état final, en lecture seule |
| `.\run_project.ps1 -Mode RoleTests` | Tests des droits sous les deux comptes, puis contrôle final |
| `.\run_project.ps1 -Mode BuildFresh -ConfirmFresh` | Reconstruction sur une PDB vide, sans nettoyage |
| `.\run_project.ps1 -Mode Report` | Régénère `CORRECTIONS_RAPPORT.html` |

## Organisation

- `scripts/00_admin` : informations, sauvegarde préalable, nettoyage, tablespaces, comptes.
- `scripts/01_schema` : schéma, index initiaux, vues et droits.
- `scripts/02_data` : génération déterministe et contrôle des distributions.
- `scripts/03_queries` : R1, R2, R3 et leurs réécritures.
- `scripts/04_performance` : référence, réécriture seule (01b), index (02), index + réécriture (03), ancien index masqué (03b), essais R2/R3 (04), coût de l'index (05).
- `scripts/05_security` : profils, audit, confidentialité, injection, tests.
- `scripts/06_backup_recovery` : Data Pump, incident et contrôle de restauration.
- `scripts/07_tests` : intégrité, habilitations et vérification finale.
- `results/evidence_20261222` : journaux d'origine du 22/12/2026, conservés sans modification.
- `docs` : modèle, dictionnaire, diagramme et bilan de conformité.

Volumes par défaut : 20 000 clients, 30 catégories, 5 000 produits, 200 000 commandes
et 600 000 lignes. Les graines fixes (`ORA_HASH`, `DBMS_RANDOM.SEED`) rendent les
données identiques à chaque reconstruction.

## Validation de la reconstruction

Le mode Rebuild a été exécuté en entier, sans saisie, sur une base de test Oracle
21c XE sous Linux (2 processeurs, 2 Go de RAM) : 44 étapes réussies en 542 s, dont
42,6 s de chargement. Ce test valide l'enchaînement, pas les performances : la durée
et les mesures à citer dans le rapport sont celles du PC Oracle 19c, écrites dans
`results/logs/durees.csv` et `CORRECTIONS_RAPPORT.html` après le lancement.

## Usage de l'IA

Des outils d'IA générative ont aidé à structurer et corriger les scripts, à analyser
les journaux et à préparer la reconstruction automatique. Les auteures vérifient et
doivent pouvoir expliquer les choix et les résultats.
