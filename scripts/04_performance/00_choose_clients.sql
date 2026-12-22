-- Choose the same two representative clients from unchanged data in every stage.
VARIABLE big_client NUMBER
VARIABLE typical_client NUMBER
BEGIN
    SELECT client_id INTO :big_client FROM (
        SELECT client_id,COUNT(*) n FROM commandes
        WHERE date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00'
        GROUP BY client_id ORDER BY n DESC,client_id
    ) WHERE ROWNUM=1;
    SELECT client_id INTO :typical_client FROM (
        SELECT client_id,COUNT(*) n FROM commandes
        WHERE date_commande>=TIMESTAMP '2025-01-01 00:00:00' AND date_commande<TIMESTAMP '2026-01-01 00:00:00'
        GROUP BY client_id HAVING COUNT(*) BETWEEN 3 AND 10
        ORDER BY ABS(COUNT(*)-5),client_id
    ) WHERE ROWNUM=1;
END;
/
