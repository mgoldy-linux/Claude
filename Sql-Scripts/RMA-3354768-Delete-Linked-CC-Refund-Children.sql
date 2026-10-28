/*
RMA 3354768 - cancel fails deleting ar_payment_details 772034 ("Linked Credit Card Refund", $0.00,
parent payment 772032). Child rows block the delete (all FKs NO ACTION):
  1. creditcard_payment_details  uid 295406      (already deleted in Play)
  2. payment_account_x_transaction uid 288602    (fk_payment_account_x_transaction_payment)
  3. remittances remittance_number 1427502       (cash drawer 300-2, in_cash_drawer = Y)

RUN AGAINST: P21Dev.allsurfaces.com / P21Play   (check the SSMS connection - no db prefix below)
Not for Prod until Efrain confirms (remittance sits in a cash drawer).
Only payment 772034 is touched; real payment 772032 is never deleted.
All-or-nothing: any wrong row count rolls everything back.
After it commits, retry the RMA cancel in P21.
*/
SET XACT_ABORT ON;
SELECT DB_NAME() AS running_in;   -- expect P21Play

-- BEFORE (rows that will go)
SELECT 'creditcard_payment_details' t, creditcard_payment_details_uid id FROM dbo.creditcard_payment_details WHERE payment_number = 772034
UNION ALL SELECT 'payment_account_x_transaction', payment_account_x_transaction_uid FROM dbo.payment_account_x_transaction WHERE payment_number = 772034
UNION ALL SELECT 'remittances', remittance_number FROM dbo.remittances WHERE payment_number = 772034;

BEGIN TRAN;

-- 1. no-op if already deleted (0 or 1 row)
DELETE FROM dbo.creditcard_payment_details
OUTPUT 'creditcard_payment_details' AS t, deleted.*
WHERE creditcard_payment_details_uid = 295406 AND payment_number = 772034
  AND auth_amount IS NULL AND retrieval_ref_number IS NULL;

-- 2. exactly 1 row
DELETE FROM dbo.payment_account_x_transaction
OUTPUT 'payment_account_x_transaction' AS t, deleted.*
WHERE payment_account_x_transaction_uid = 288602 AND payment_number = 772034 AND transaction_no = 3354768;
IF @@ROWCOUNT <> 1 BEGIN ROLLBACK; RAISERROR('payment_account_x_transaction: expected 1 row - rolled back',16,1); RETURN; END

-- 3. exactly 1 row
DELETE FROM dbo.remittances
OUTPUT 'remittances' AS t, deleted.*
WHERE remittance_number = 1427502 AND payment_number = 772034 AND order_no = 3354768;
IF @@ROWCOUNT <> 1 BEGIN ROLLBACK; RAISERROR('remittances: expected 1 row - rolled back',16,1); RETURN; END

-- AFTER (inside the txn): nothing left for 772034 in the three children, 772032 intact
SELECT (SELECT COUNT(*) FROM dbo.creditcard_payment_details    WHERE payment_number = 772034) AS cc_left,
       (SELECT COUNT(*) FROM dbo.payment_account_x_transaction WHERE payment_number = 772034) AS pax_left,
       (SELECT COUNT(*) FROM dbo.remittances                   WHERE payment_number = 772034) AS rem_left,
       (SELECT COUNT(*) FROM dbo.ar_payment_details            WHERE payment_number = 772032) AS parent_772032_present;  -- expect 0,0,0,1

COMMIT;
-- To inspect before committing, comment out COMMIT and run ROLLBACK instead.
