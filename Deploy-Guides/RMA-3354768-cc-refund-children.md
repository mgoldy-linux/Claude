# RMA 3354768 - delete leftover Linked Credit Card Refund children

**Artifact:** `Sql-Scripts\RMA-3354768-Delete-Linked-CC-Refund-Children.sql` (one-off data fix, no ticket)
**Environments:** Play (done, verified 2026-10-28) -> Prod P21 (done 2026-10-28 by Efrain, no issues; verified read-only: children 0, order cancelled)

## What it does
Deletes the three child rows that stop P21 deleting `ar_payment_details` 772034 (a $0.00 refund that never reached the card
processor): `creditcard_payment_details` 295406, `payment_account_x_transaction` 288602, `remittances` 1427502 (cash drawer
300-2). Payment 772032 (the real $3.39) is not touched.

## Deploy order / steps
1. SSMS connection to the target (`P21` on the Prod SQL server). The first result set must show the right DB name.
2. Run the script. Expected: BEFORE lists 3 rows (2 if the cc stub is already gone), AFTER shows `0,0,0,1`, then COMMIT.
3. Retry the RMA 3354768 cancel in P21. P21 deletes 772034 itself.
4. If a different FK error appears: list FKs on `ar_payment_details`, count rows for 772034, extend the script.

## Verification
Cancel succeeds; `SELECT COUNT(*) FROM dbo.ar_payment_details WHERE payment_number = 772034` = 0; 772032 still present.

## Rollback
The script's OUTPUT clause prints every deleted row (save the grid). Re-INSERT from those rows if ever needed; all three
were $0.00 / empty records from 2022.

## Notes
- Prod ids were only partly read (295406). Key guards in the script roll everything back on a mismatch.
- The remittance row sits in a cash drawer: Efrain was asked and approved.

## Outcome
Prod: all three children gone, order 3354768 `cancel_flag = Y`, 772032 intact. Payment row 772034 still exists as a childless $0.00 row (harmless).
