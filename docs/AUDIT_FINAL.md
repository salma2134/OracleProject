# Audit final de conformité — preuves de l'exécution réelle du 22 décembre 2026

| Exigence | Preuve / résultat | État |
|---|---|---|
| Cinq tables, relations, contraintes | 36 contraintes validées ; tests corrigés 10/10 rapportés dans la conversation | Réalisé ; joindre la preuve console corrigée si disponible |
| Volumes | 20 000 / 30 / 5 000 / 200 000 / 600 000 | Validé (phase3/validation_donnees.log) |
| Distributions | Top 20 % : 80,05 % des quantités ; annulées 5,09 % ; juillet/décembre ~25 000 commandes ; 200 gros clients | Validé |
| Stockage | Tables 28,313 Mio ; index 47,938 Mio avant, 54,938 après ; nouvel index 7 Mio | Validé (validation_donnees, final_storage, index_setup) |
| Habilitations | Rôles installés ; reporting et procédure sécurisée testés réellement | Tests sous les deux comptes exécutés par le script maître : ORA-01031 et ORA-00942 dans `results/logs/final/` après lancement |
| Sauvegarde | T0 = 22/12/2026 14:56:59.900 UTC, SCN 2290710 ; Data Pump 28 s ; dump 23 990 272 octets (console) | Validé |
| Incident | T1 = 15:07:05.006 ; suppression 5 045 commandes / 15 135 lignes ; 3 commandes / 9 lignes ajoutées post-T0 | Validé |
| Restauration | Import final ECOM_RECOVERED, elapsed Data Pump 5 s ; 36 contraintes, 0 orphelin, 24 totaux mensuels égaux | Validé |
| RPO | 10 min 5,106 s ; perte 3 commandes, 9 lignes, 18 079,74 unités monétaires | Validé |
| R1-R3 | 25 mesures baseline et 25 index ; R1 réécrite 10 mesures | Validé |
| Équivalence | Double MINUS R1, 0 différence pour deux clients ; sorties inchangées pour index seul | Validé |
| Coût index | 10 000 commandes, médianes 19 / 56 ms ; 978 / 21 181 lectures ; redo 932 376 / 2 912 964 octets | Validé |
| Profil et verrouillage | 5 tentatives, verrouillage 1 jour, 90 jours, ORA12C_VERIFY_FUNCTION, propriétaire LOCKED | Validé |
| Audit | 2 DELETE, 1 UPDATE sur laboratoire isolé, auteur SYS, poste, heure, texte SQL ; 10 000 lignes, 1 trace, 382 + 26 caractères | Validé |
| Données personnelles | Lecture directe CLIENTS refusée ORA-00942 ; 5 régions agrégées (4 000 chacune) ; 3 vues autorisées sans identifiants directs | Validé ; client_id dans V_REPORTING_COMMANDES est un identifiant indirect nécessaire à R1 |
| Injection | Nom normal 1/1, injection 20 000/0 ; exécution version sûre par opérateur, accès version vulnérable refusé | Validé |
| Script maître et reconstruction | Orchestrateur à 3 modes : BuildFresh (PDB vide uniquement, garde-fou en tête), Verify (défaut, lecture seule), RoleTests ; aucun mode ne supprime d'objets existants | BuildFresh complet réussi (39 étapes, 205 s) sur une base de test 21c XE Linux ; sur le PC 19c : Verify et RoleTests à exécuter, BuildFresh à valider sur une PDB vide neuve |
| Rapport / soutenance | À finaliser avec noms du binôme et preuves | Restant |

## Résultats détaillés des performances

| Cas | Baseline (ms / lectures) | Index seul | Index + réécriture |
|---|---|---|---|
| R1 gros | 0,881 / 59 | 1,106 / 615 | 0,225 / 72 |
| R1 typique | 0,220 / 18 | 0,215 / 18 | 0,134 / 18 |
| R2 1 mois | 140,997 / 3181 | 146,772 / 3181 | non testée |
| R2 12 mois | 282,742 / 3181 | 307,597 / 3181 | non testée |
| R3 3 mois | 136,953 / 3173 | 141,042 / 3173 | non testée |

L'index seul est défavorable à R1 gros ; la réécriture évite de joindre et
d'agréger 189 commandes (567 lignes), en limitant à 20 commandes (60 lignes).
Gain de latence médian de 74,46 % et 39,09 %, mais lectures de R1 gros légèrement
plus élevées qu'avant. Le surcoût temporel des insertions est +194,74 %.
Le coût de l'audit est un compte de traces et longueur de texte, pas une
mesure de l'espace disque physique. L'import Data Pump est chronométré côté
serveur (5 s) ; l'incident validé à 15:07:05.577 et la validation finale
à 15:10:37.430 donnent 3 min 31,853 s de délai incident-vers-validation,
incluant les opérations humaines et les contrôles, à distinguer du job import.

## Corrections et traçabilité

- Les anciens scripts maîtres de phase 1 étaient des squelettes : remplacés
  par un orchestrateur PowerShell unique. Les squelettes redondants et .bak
  ont été retirés de la copie de livraison ; le projet source n'est pas modifié.
- Les ID clients et cardinalités de l'expérience initiale ne sont plus des
  préconditions figées pour les variantes. Les tests de récupération et
  d'audit calculent le mois ciblé à partir de la base principale.
- Les dates T0/T1 d'une nouvelle récupération sont journalisées, pas reprises
  depuis les dates du 22 décembre. Export/import automatisés, mots de passe
  générés dans `config/secrets_local.sql` (exclu du dépôt, permissions limitées au compte Windows courant). Les archives de récupération d'origine restent inchangées.
- En fin de reconstruction les privilèges temporaires Data Pump sont retirés,
  les clones sont verrouillés ; la base actuelle n'est pas modifiée.
- Deux tests par vrais comptes ont été ajoutés (DML permis/rollback, DML refusés).
- Le journal 02_users.log historique documente un ancien échec ORA-01741 ;
  ce n'est pas une preuve de création des comptes. Les états ultérieurs des
  comptes et les connexions réussies prouvent leur installation.
- Le ZIP reçu ne contenait pas de captures ni de config réseau ; un exemple
  local de config réseau est fourni. Ajouter les captures depuis le PC.
- Le chargement FORALL et l'orchestrateur complet ont été exécutés d'un seul
  coup sur la base de test 21c XE Linux. Le mode destructif qui supprimait puis
  reconstruisait les objets a été retiré : BuildFresh refuse tout conflit sans
  rien supprimer ni créer, et Verify/RoleTests ne modifient pas la base.
- Les environnements sont distingués : mesures du rapport sur Oracle 19c Windows
  (22/12/2026), test d'enchaînement complet sur 21c XE Linux, validation du
  lanceur sur 19c encore à exécuter après fusion.

## Références techniques


Oracle Database 19c SQL Language Reference, SQL Tuning Guide, Database Security
Guide, Database Utilities et documentation SQL*Plus (docs.oracle.com).
Les données sont synthétiques ; TDE/Data Redaction/Flashback physiques non
activés dans ce laboratoire. NOARCHIVELOG observé : une restauration RMAN
à un instant donné nécessiterait sauvegardes/archivelogs adéquats ; une
récupération fine par flashback dépend des prérequis et de la rétention undo.
