-- Arguments: clients categories produits commandes. Exactly 3 lines/order.
-- Deterministic ORA_HASH seeds, synthetic identities, no real PII.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET DEFINE ON
SET VERIFY OFF
SET FEEDBACK ON
SET TIMING ON
SET SQLBLANKLINES ON
DEFINE nc = &1
DEFINE nk = &2
DEFINE np = &3
DEFINE no = &4
ALTER SESSION SET CONTAINER=ORCLPDB;
ALTER SESSION SET CURRENT_SCHEMA=ECOM_OWNER;
ALTER SESSION SET NLS_CALENDAR='GREGORIAN';
DECLARE n NUMBER;
BEGIN
    IF &nc < 2 OR &nk < 1 OR &np < 15 OR &no < 1 OR
       &nc != TRUNC(&nc) OR &nk != TRUNC(&nk) OR &np != TRUNC(&np) OR &no != TRUNC(&no) THEN
        RAISE_APPLICATION_ERROR(-20010,'Invalid volumes');
    END IF;
    SELECT (SELECT COUNT(*) FROM clients)+(SELECT COUNT(*) FROM categories)+
           (SELECT COUNT(*) FROM produits)+(SELECT COUNT(*) FROM commandes)+
           (SELECT COUNT(*) FROM lignes_commande) INTO n FROM dual;
    IF n != 0 THEN RAISE_APPLICATION_ERROR(-20011,'Tables nonempty; no load'); END IF;
END;
/
INSERT INTO categories(categorie_id,nom,description)
SELECT seq_categories.NEXTVAL,'Categorie '||n,'Categorie synthetique '||n
FROM (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= &nk);

INSERT INTO clients(client_id,nom,prenom,email,telephone,adresse,ville,region)
SELECT seq_clients.NEXTVAL,'Client '||n,'Prenom '||n,'client'||n||'@example.invalid',
       '+212 000 '||LPAD(n,6,'0'),n||' rue Synthetique',
       CASE MOD(n,5) WHEN 0 THEN 'Tanger' WHEN 1 THEN 'Casablanca' WHEN 2 THEN 'Rabat' WHEN 3 THEN 'Fes' ELSE 'Marrakech' END,
       CASE MOD(n,5) WHEN 0 THEN 'Tanger-Tetouan-Al Hoceima' WHEN 1 THEN 'Casablanca-Settat' WHEN 2 THEN 'Rabat-Sale-Kenitra' WHEN 3 THEN 'Fes-Meknes' ELSE 'Marrakech-Safi' END
FROM (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= &nc);

INSERT INTO produits(produit_id,categorie_id,nom,prix_courant,stock)
WITH nums AS (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= &np),
cats AS (SELECT categorie_id,ROW_NUMBER() OVER(ORDER BY categorie_id) rn FROM categories)
SELECT seq_produits.NEXTVAL,c.categorie_id,'Produit '||n,
       ROUND(10+ORA_HASH(n,199990,20261222)/100,2),ORA_HASH(n,500,20261223)
FROM nums JOIN cats c ON c.rn=1+MOD(n-1,&nk);

-- 30% orders target first 1% of clients; 40% target July/December.
INSERT INTO commandes(commande_id,client_id,date_commande,statut)
WITH nums AS (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= &no),
cl AS (SELECT client_id,ROW_NUMBER() OVER(ORDER BY client_id) rn FROM clients),
choices AS (
    SELECT n,
      CASE WHEN ORA_HASH(n,99,20261224)<30
        THEN 1+MOD(ORA_HASH(n,4294967295,20261225),GREATEST(1,TRUNC(&nc/100)))
        ELSE GREATEST(1,TRUNC(&nc/100))+1+
             MOD(ORA_HASH(n,4294967295,20261226),&nc-GREATEST(1,TRUNC(&nc/100))) END crn,
      CASE WHEN ORA_HASH(n,99,20261227)<40
        THEN CASE ORA_HASH(n,3,20261228) WHEN 0 THEN 6 WHEN 1 THEN 11 WHEN 2 THEN 18 ELSE 23 END
        ELSE ORA_HASH(n,23,20261229) END m,
      ORA_HASH(n,99,20261230) st
    FROM nums
), dates_m AS (
    SELECT choices.*,ADD_MONTHS(DATE '2024-01-01',m) month_start FROM choices
)
SELECT seq_commandes.NEXTVAL,cl.client_id,
       CAST(month_start+MOD(ORA_HASH(n,4294967295,20261231),
         LAST_DAY(month_start)-month_start+1)+ORA_HASH(n,86399,20261232)/86400 AS TIMESTAMP),
       CASE WHEN st<5 THEN 'ANNULEE' WHEN st<13 THEN 'EN_ATTENTE'
            WHEN st<25 THEN 'PAYEE' WHEN st<40 THEN 'EXPEDIEE' ELSE 'LIVREE' END
FROM dates_m JOIN cl ON cl.rn=dates_m.crn;

-- Generate three distinct products per order in batches.
-- DBMS_RANDOM seed controls product choices, quantities, historical prices.
PROMPT Generating order lines in batches...
DECLARE
    TYPE num_array IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    order_ids num_array;
    product_ids num_array;
    product_prices num_array;
    b_cmd num_array;
    b_prod num_array;
    b_qty num_array;
    b_price num_array;
    batch_count PLS_INTEGER := 0;
    popular_count PLS_INTEGER;
    popular_base PLS_INTEGER;
    other_base PLS_INTEGER;
    p PLS_INTEGER;
    PROCEDURE flush_batch IS
    BEGIN
        IF batch_count > 0 THEN
            FORALL k IN 1..batch_count
                INSERT INTO lignes_commande
                (ligne_id, commande_id, produit_id, quantite, prix_unitaire)
                VALUES (seq_lignes.NEXTVAL, b_cmd(k), b_prod(k),
                        b_qty(k), b_price(k));
            batch_count := 0;
        END IF;
    END;
BEGIN
    DBMS_RANDOM.SEED(20261233);
    SELECT commande_id BULK COLLECT INTO order_ids
    FROM commandes ORDER BY commande_id;
    SELECT produit_id, prix_courant BULK COLLECT INTO product_ids, product_prices
    FROM produits ORDER BY produit_id;
    popular_count := TRUNC(product_ids.COUNT / 5);
    FOR i IN 1..order_ids.COUNT LOOP
        popular_base := TRUNC(DBMS_RANDOM.VALUE(0, popular_count));
        other_base := TRUNC(DBMS_RANDOM.VALUE(0, product_ids.COUNT - popular_count));
        FOR j IN 1..3 LOOP
            IF DBMS_RANDOM.VALUE < 0.8 THEN
                p := 1 + MOD(popular_base + j - 1, popular_count);
            ELSE
                p := popular_count + 1 + MOD(other_base + j - 1, product_ids.COUNT - popular_count);
            END IF;
            batch_count := batch_count + 1;
            b_cmd(batch_count) := order_ids(i);
            b_prod(batch_count) := product_ids(p);
            b_qty(batch_count) := TRUNC(DBMS_RANDOM.VALUE(1, 6));
            b_price(batch_count) := GREATEST(0.01,
                ROUND(product_prices(p) * DBMS_RANDOM.VALUE(0.85, 1.15), 2));
            IF batch_count >= 10000 THEN
                flush_batch;
            END IF;
        END LOOP;
    END LOOP;
    flush_batch;
END;
/
PROMPT ORDER_LINES_GENERATED

DECLARE n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM clients;
    IF n != &nc THEN RAISE_APPLICATION_ERROR(-20020,'Client count'); END IF;
    SELECT COUNT(*) INTO n FROM categories;
    IF n != &nk THEN RAISE_APPLICATION_ERROR(-20021,'Category count'); END IF;
    SELECT COUNT(*) INTO n FROM produits;
    IF n != &np THEN RAISE_APPLICATION_ERROR(-20022,'Product count'); END IF;
    SELECT COUNT(*) INTO n FROM commandes;
    IF n != &no THEN RAISE_APPLICATION_ERROR(-20023,'Order count'); END IF;
    SELECT COUNT(*) INTO n FROM lignes_commande;
    IF n != 3*&no THEN RAISE_APPLICATION_ERROR(-20024,'Line count'); END IF;
END;
/
COMMIT;
PROMPT LOAD_COMMITTED
EXIT SUCCESS
