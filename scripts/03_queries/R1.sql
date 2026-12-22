-- R1: 20 most recent orders, all statuses, including orders without lines.
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R1_BASE*/
       c.commande_id, c.date_commande, c.statut,
       NVL(SUM(l.quantite*l.prix_unitaire),0) AS montant_total
FROM commandes c LEFT JOIN lignes_commande l ON l.commande_id=c.commande_id
WHERE c.client_id=:id_client
  AND c.date_commande>=TO_TIMESTAMP(:date_debut,'YYYY-MM-DD')
  AND c.date_commande<TO_TIMESTAMP(:date_fin,'YYYY-MM-DD')
GROUP BY c.commande_id,c.date_commande,c.statut
ORDER BY c.date_commande DESC,c.commande_id DESC
FETCH FIRST 20 ROWS ONLY;
