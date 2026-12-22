-- R1 rewrite: select the 20 orders before joining and aggregating their lines.
SELECT /*+ GATHER_PLAN_STATISTICS */ /*ECOM_R1_REWRITE*/
       c.commande_id, c.date_commande, c.statut,
       NVL(SUM(l.quantite*l.prix_unitaire),0) AS montant_total
FROM (
    SELECT commande_id,date_commande,statut
    FROM commandes
    WHERE client_id=:id_client
      AND date_commande>=TO_TIMESTAMP(:date_debut,'YYYY-MM-DD')
      AND date_commande<TO_TIMESTAMP(:date_fin,'YYYY-MM-DD')
    ORDER BY date_commande DESC,commande_id DESC
    FETCH FIRST 20 ROWS ONLY
) c LEFT JOIN lignes_commande l ON l.commande_id=c.commande_id
GROUP BY c.commande_id,c.date_commande,c.statut
ORDER BY c.date_commande DESC,c.commande_id DESC;
