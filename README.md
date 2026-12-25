# Oracle E-commerce — Administration, optimisation et sécurité

Projet LSI sur Oracle Database Enterprise Edition 19c (19.3.0.0.0), Windows natif.
CDB ORCL, PDB ORCLPDB, SID ORCL, service ORCLPDB sur localhost:1521.


## ERD Diagram

<img width="653" height="326" alt="image" src="https://github.com/user-attachments/assets/cbf36a80-ba02-4db6-9f90-8135ec9c3e1b" />

## Lancer tout le projet

1. Copier ce dossier sur le PC où Oracle est installé, par exemple `C:\projet_oracle`.
2. Double-cliquer sur `LANCER_TOUT.bat` : il lance une **vérification en lecture seule**
   de la base existante. Aucune saisie n'est demandée, rien n'est supprimé ni reconstruit.
3. Attendre le message `TERMINE : MASTER COMPLETED: Verify`.

En PowerShell, les modes disponibles sont :

| Commande | Effet |
|---|---|
| `.\run_project.ps1 -Mode Verify` (défaut) | Contrôle de l'état final, en lecture seule |
| `.\run_project.ps1 -Mode RoleTests` | Tests des droits sous les deux comptes, puis contrôle final |
| `.\run_project.ps1 -Mode BuildFresh -ConfirmFresh` | Reconstruction complète **sur une PDB vide uniquement** |

**Sécurité : aucun mode ne supprime les comptes, rôles, tablespaces ou données existants.**
Le mode `BuildFresh` commence par un garde-fou (`scripts/00_admin/00_guard_fresh.sql`) :
si un objet du projet existe déjà, il s'arrête sans rien créer ni supprimer, et il faut
utiliser `Verify` ou `RoleTests`. Pour reconstruire, il faut donc d'abord créer une PDB
vide nommée `ORCLPDB` (opération manuelle, hors script), puis lancer `BuildFresh`.

Résultats :

- `results/logs` : journaux, plans et mesures du lancement ;
- avant chaque lancement, les anciens journaux sont copiés dans
  `results/logs_archive/logs_<horodatage>` ; `results/evidence_20261222` n'est jamais modifié ;
- `results/logs/durees.csv` : durée de chaque étape, dont le chargement (mode BuildFresh) ;
- `config/secrets_local.sql` : mots de passe générés pour les comptes de test.
  Ce fichier est exclu du dépôt (`.gitignore`) et ses permissions sont limitées au
  compte Windows courant ; le fichier temporaire Data Pump contenant un mot de passe
  est lui aussi protégé et supprimé après chaque appel. Ne jamais publier ces fichiers.

En cas d'échec d'un `BuildFresh`, la PDB contient des objets partiels : corriger la cause,
créer une nouvelle PDB vide, puis relancer. `Verify` et `RoleTests` sont relançables tels quels.

## Prérequis

- Oracle 19c démarré (instance et listener), PDB `ORCLPDB` ouverte en READ WRITE.
- SQL*Plus, expdp et impdp dans le même Oracle Home, sur la machine du serveur.
- Compte Windows membre du groupe ORA_DBA ; PowerShell 5.1 ou supérieur.
- Audit actif (`audit_trail` différent de `NONE`), valeur habituelle d'une installation standard.

Oracle Home et SID sont détectés à partir du service Windows. En cas d'échec :
`.\run_project.ps1 -Mode Verify -OracleHome 'C:\chemin\dbhome_1' -OracleSid ORCL`.

## Organisation

- `scripts/00_admin` : informations, garde-fou « base vide », tablespaces, comptes.
- `scripts/01_schema` : schéma, index initiaux, vues et droits.
- `scripts/02_data` : génération déterministe et contrôle des distributions.
- `scripts/03_queries` : R1, R2, R3 et la réécriture de R1.
- `scripts/04_performance` : référence (01), index (02), index + réécriture (03), coût de l'index (05).
- `scripts/05_security` : profils, audit, confidentialité, injection, tests.
- `scripts/06_backup_recovery` : Data Pump, incident et contrôle de restauration.
- `scripts/07_tests` : intégrité, habilitations et vérification finale.
- `results/evidence_20261222` : journaux d'origine du 22/12/2026, conservés sans modification.
- `docs` : modèle, dictionnaire, diagramme et bilan de conformité.

Volumes par défaut : 20 000 clients, 30 catégories, 5 000 produits, 200 000 commandes
et 600 000 lignes. Les graines fixes (`ORA_HASH`, `DBMS_RANDOM.SEED`) rendent les
données identiques à chaque reconstruction.

## Environnements de test : ne pas confondre

| Test | Environnement | Ce qu'il prouve |
|---|---|---|
| Mesures du rapport (parties 1 à 4) | PC de Salma : Oracle 19c EE 19.3 Windows, CDB `ORCL` / PDB `ORCLPDB`, le 22/12/2026 | Les résultats chiffrés du rapport (preuves dans `results/evidence_20261222`) |
| Reconstruction automatique complète (`BuildFresh`) | Base de test Oracle XE 21c Linux hors PC étudiant : 39 étapes en 205 s, dont 47,1 s de chargement | Que les scripts s'enchaînent seuls sur une base vide ; **pas** les performances 19c |
| Validation du nouveau lanceur sur 19c Windows | PC de Salma, après fusion de cette branche : `Verify` puis `RoleTests` sur la base existante | Que le lanceur fonctionne sur leur Oracle 19c, sans rien détruire |

Le `BuildFresh` complet sur Oracle 19c Windows reste à exécuter sur une PDB vide
`ORCLPDB` neuve. Tant qu'il n'a pas été fait, ne pas écrire dans le rapport que la
reconstruction a été validée sur 19c, et ne pas citer les durées du test 21c Linux
comme des résultats du projet.

## Usage de l'IA

Des outils d'IA générative ont aidé à structurer et corriger les scripts, à analyser
les journaux et à préparer la reconstruction automatique. Les auteures vérifient et
doivent pouvoir expliquer les choix et les résultats.
