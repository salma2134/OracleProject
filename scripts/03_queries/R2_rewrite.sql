-- R2 rewrite: aggregate by month and product first, then join products and categories.
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R2_REWRITE*/
       v.mois, ca.categorie_id,ca.nom AS categorie,
       SUM(v.montant) AS montant_ventes
FROM (
    SELECT /*+ NO_MERGE */ TRUNC(c.date_commande,'MM') AS mois,l.produit_id,
           SUM(l.quantite*l.prix_unitaire) AS montant
    FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
    WHERE c.statut<>'ANNULEE'
      AND c.date_commande>=TO_TIMESTAMP(:date_debut,'YYYY-MM-DD')
      AND c.date_commande<TO_TIMESTAMP(:date_fin,'YYYY-MM-DD')
    GROUP BY TRUNC(c.date_commande,'MM'),l.produit_id
) v JOIN produits p ON p.produit_id=v.produit_id
JOIN categories ca ON ca.categorie_id=p.categorie_id
GROUP BY v.mois,ca.categorie_id,ca.nom
ORDER BY mois,categorie,ca.categorie_id;
