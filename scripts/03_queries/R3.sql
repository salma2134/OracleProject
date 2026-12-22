-- R3: ten products by quantity; deterministic ties.
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R3_BASE*/
       p.produit_id,p.nom,SUM(l.quantite) AS quantite_totale
FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
JOIN produits p ON p.produit_id=l.produit_id
WHERE c.statut<>'ANNULEE'
  AND c.date_commande>=TO_TIMESTAMP(:date_debut,'YYYY-MM-DD')
  AND c.date_commande<TO_TIMESTAMP(:date_fin,'YYYY-MM-DD')
GROUP BY p.produit_id,p.nom
ORDER BY quantite_totale DESC,p.produit_id
FETCH FIRST 10 ROWS ONLY;
