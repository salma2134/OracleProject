-- R3 rewrite: find the ten product ids first, read product names only for them.
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R3_REWRITE*/
       p.produit_id,p.nom,v.quantite_totale
FROM (
    SELECT l.produit_id,SUM(l.quantite) AS quantite_totale
    FROM commandes c JOIN lignes_commande l ON l.commande_id=c.commande_id
    WHERE c.statut<>'ANNULEE'
      AND c.date_commande>=TO_TIMESTAMP(:date_debut,'YYYY-MM-DD')
      AND c.date_commande<TO_TIMESTAMP(:date_fin,'YYYY-MM-DD')
    GROUP BY l.produit_id
    ORDER BY quantite_totale DESC,l.produit_id
    FETCH FIRST 10 ROWS ONLY
) v JOIN produits p ON p.produit_id=v.produit_id
ORDER BY v.quantite_totale DESC,p.produit_id;
