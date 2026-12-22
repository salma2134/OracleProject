-- R2: monthly sales by category; canceled orders excluded.
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R2_BASE*/
       TRUNC(c.date_commande,'MM') AS mois, ca.categorie_id,ca.nom AS categorie,
       SUM(l.quantite*l.prix_unitaire) AS montant_ventes
FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
JOIN produits p ON p.produit_id=l.produit_id
JOIN categories ca ON ca.categorie_id=p.categorie_id
WHERE c.statut<>'ANNULEE'
  AND c.date_commande>=TO_TIMESTAMP(:date_debut,'YYYY-MM-DD')
  AND c.date_commande<TO_TIMESTAMP(:date_fin,'YYYY-MM-DD')
GROUP BY TRUNC(c.date_commande,'MM'),ca.categorie_id,ca.nom
ORDER BY mois,categorie,ca.categorie_id;
