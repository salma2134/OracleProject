-- Tests precis des contraintes, transactions annulees.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK ON
SET DEFINE OFF
ALTER SESSION SET CONTAINER=ORCLPDB;
SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET CURRENT_SCHEMA=ECOM_OWNER;
DECLARE
    failures PLS_INTEGER := 0;
    PROCEDURE expect_reject(label VARCHAR2, stmt VARCHAR2, expected_code NUMBER, expected_constraint VARCHAR2) IS
    BEGIN
        SAVEPOINT test_case;
        BEGIN
            EXECUTE IMMEDIATE stmt;
            failures := failures + 1;
            DBMS_OUTPUT.PUT_LINE('FAIL ' || label || ': accepted');
        EXCEPTION WHEN OTHERS THEN
            IF SQLCODE = expected_code AND INSTR(UPPER(SQLERRM), expected_constraint) > 0 THEN
                DBMS_OUTPUT.PUT_LINE('PASS ' || label || ': ' || SQLERRM);
            ELSE
                failures := failures + 1;
                DBMS_OUTPUT.PUT_LINE('FAIL ' || label || ': ' || SQLERRM);
            END IF;
        END;
        ROLLBACK TO test_case;
    END;
BEGIN
    INSERT INTO clients(client_id,nom,email) VALUES(910000001,'TEST','phase2-test@example.invalid');
    INSERT INTO categories(categorie_id,nom) VALUES(910000001,'TEST_PHASE2');
    INSERT INTO produits(produit_id,categorie_id,nom,prix_courant,stock) VALUES(910000001,910000001,'TEST',1,2);
    INSERT INTO produits(produit_id,categorie_id,nom,prix_courant,stock) VALUES(910000002,910000001,'TEST2',2,2);
    INSERT INTO commandes(commande_id,client_id,date_commande,statut) VALUES(910000001,910000001,SYSTIMESTAMP,'EN_ATTENTE');
    INSERT INTO lignes_commande(ligne_id,commande_id,produit_id,quantite,prix_unitaire) VALUES(910000001,910000001,910000001,1,1);
    expect_reject('duplicate email','INSERT INTO clients(client_id,nom,email) VALUES(910000002,''T'',''phase2-test@example.invalid'')',-1,'UQ_CLIENTS_EMAIL');
    expect_reject('negative quantity','INSERT INTO lignes_commande VALUES(910000002,910000001,910000002,-1,1)',-2290,'CK_LIGNE_QTE');
    expect_reject('zero quantity','INSERT INTO lignes_commande VALUES(910000002,910000001,910000002,0,1)',-2290,'CK_LIGNE_QTE');
    expect_reject('fractional quantity','INSERT INTO lignes_commande VALUES(910000002,910000001,910000002,1.5,1)',-2290,'CK_LIGNE_QTE');
    expect_reject('invalid status','INSERT INTO commandes VALUES(910000002,910000001,SYSTIMESTAMP,''INCONNU'')',-2290,'CK_COMMANDES_STATUT');
    expect_reject('invalid client FK','INSERT INTO commandes VALUES(910000003,999999999,SYSTIMESTAMP,''PAYEE'')',-2291,'FK_COMMANDES_CLIENT');
    expect_reject('zero product price','INSERT INTO produits VALUES(910000003,910000001,''BAD'',0,0)',-2290,'CK_PRODUITS_PRIX');
    expect_reject('negative historical price','INSERT INTO lignes_commande VALUES(910000002,910000001,910000002,1,-1)',-2290,'CK_LIGNE_PRIX');
    expect_reject('invalid product FK','INSERT INTO lignes_commande VALUES(910000003,910000001,999999999,1,1)',-2291,'FK_LIGNES_PROD');
    expect_reject('duplicate product per order','INSERT INTO lignes_commande VALUES(910000002,910000001,910000001,2,1)',-1,'UQ_LIGNE_CMD_PROD');
    ROLLBACK;
    IF failures > 0 THEN
        RAISE_APPLICATION_ERROR(-20002, failures || ' incorrect constraint test(s)');
    END IF;
END;
/
PROMPT TESTS_CONTRAINTES_PASS: 10/10
EXIT SUCCESS ROLLBACK
