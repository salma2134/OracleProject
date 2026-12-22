# Oracle E-commerce — Administration, optimisation et sécurité

Projet LSI sur Oracle Database Enterprise Edition 19c (19.3.0.0.0), Windows natif.
CDB ORCL, PDB ORCLPDB, SID ORCL, service ORCLPDB sur localhost:1521.


## ERD Diagram

<img width="653" height="326" alt="image" src="https://github.com/user-attachments/assets/cbf36a80-ba02-4db6-9f90-8135ec9c3e1b" />


## Organisation

- `scripts/00_admin` : environnement, stockage, comptes.
- `scripts/01_schema` : schéma, index initiaux, vues et droits.
- `scripts/02_data` : génération déterministe et contrôle des distributions.
- `scripts/03_queries` : R1, R2, R3 et variante optimisée de R1.
- `scripts/04_performance` : mesures initiales, index, réécriture et coût.
- `scripts/05_security` : profils, audit, confidentialité, injection, tests.
- `scripts/06_backup_recovery` : Data Pump, incident et contrôle de restauration.
- `scripts/07_tests` : intégrité, habilitations et vérification finale.
- `run_project.ps1` : orchestrateur maître (Windows PowerShell).
- `results/evidence_20261222` : journaux réels reçus de l'exécution du 22/12/2026, conservés sans modification ; ne pas confondre avec les résultats d'un nouveau lancement.
- `results/logs` : journaux des prochains lancements, créés automatiquement.
- `docs` : modèle, bilan et limites de reproduction.
- `config/recovery_net` : alias réseau local sans mot de passe.

## Prérequis

Oracle 19c installé, services instance/listener démarrés, PDB ORCLPDB READ WRITE,
SQL*Plus/expdp/impdp du même Oracle Home, authentification Windows SYSDBA,
PowerShell 5.1 ou supérieur. Les scripts de tablespaces supposent le chemin
serveur C:\APP\ORACLE\ORADATA\ORCL\ORCLPDB. Vérifier le chemin et l'espace libre
avant toute nouvelle installation. Le serveur et le client Data Pump sont ici
sur la même machine Windows. L'alias TCP est indépendant de l'authentification
locale SYSDBA.

## Utilisation sur la base déjà construite — recommandée

Depuis la racine extraite, sans reconstruire ni charger les données :

```powershell
.\run_project.ps1 -Mode Verify
.\run_project.ps1 -Mode RoleTests
```

Verify contrôle l'état actuel en lecture seule. RoleTests vérifie réellement les
droits des deux comptes de test (mots de passe saisis dans SQL*Plus) ; les DML
positifs sont annulés. Les tests négatifs ne doivent créer aucun objet.
Les anciens résultats restent dans evidence_20261222.

## Reconstruction sur un environnement neuf

**Ne pas exécuter sur la base actuelle.** La PDB doit être vierge de comptes,
rôles et objets de ce projet. Le maître n'efface aucune base et ne remet jamais
à zéro un compte existant. En cas d'état partiel, il s'arrête et conserve ses
preuves ; inspecter les étapes accomplies avant reprise.

```powershell
.\run_project.ps1 -Mode BuildFresh -ConfirmFresh
```

Ordre : préflight, tablespaces/comptes, schéma/habilitations, intégrité, génération
et distributions, sauvegarde Data Pump T0 et restauration comparative, baseline
R1–R3, index, réécriture, coût d'index, profils/audit, confidentialité/injection,
tests par comptes, verrouillage automatique puis déverrouillage opérateur,
validation finale. Utiliser des mots de passe forts propres à chaque compte,
sans guillemets/apostrophes/esperluette pour la saisie SQL*Plus des comptes neufs.
Ils sont demandés interactivement et ne doivent être ni saisis dans les
arguments de processus ni stockés dans le dépôt. Le maître utilise l'alias
TCP fourni ; adapter le port et le service si nécessaire.

Les volumes par défaut sont 20 000 clients, 30 catégories, 5 000 produits,
200 000 commandes et 600 000 lignes. Le générateur emploie ORA_HASH avec
graines et DBMS_RANDOM.SEED pour le lot des lignes. La durée exacte du
chargement initial complet n'a pas été archivée ; la première génération
observée a souffert d'un traitement lent des lignes. La variante FORALL
a été préparée ensuite et n'a pas encore été chronométrée depuis une base
neuve. Ne pas présenter une estimation comme une mesure réelle.

Le maître de reconstruction et les adaptations paramétriques de fin de projet
ont subi un contrôle statique, mais pas un lancement complet sur une seconde
instance vide ; ne pas prétendre à une reconstruction intégralement validée.
Les secrets nécessitent des saisies interactives. Pour une automatisation sans
saisie, utiliser un portefeuille Oracle ou un gestionnaire de secrets autorisé.

Les anciens scripts squelettes et doublons .bak sont exclus de cette version.
Le dump de sauvegarde n'est pas fourni dans l'archive : il est recréé par Data Pump.
Les données principales existantes ne sont pas modifiées par Verify.
L'usage d'IA générative pour structurer/corriger les scripts et analyser les logs
est déclaré ; les auteurs vérifient et comprennent les choix et les résultats.
