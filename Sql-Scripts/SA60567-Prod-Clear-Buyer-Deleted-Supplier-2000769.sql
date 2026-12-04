/*
SA 60567 - Supplier Buyer Updates (Prod follow-up, 2026-12-04)

Mass update cleared the buyer on every active supplier in the ticket EXCEPT 2000769
(3A Composites USA Inc) - it has delete_flag = 'Y', so Supplier Maintenance skipped it.
This clears the buyer on that one row directly.

Rollback value: buyer_id = 1045 (Anthony Basic). Also in
"SA 60567 - Prod buyer rollback snapshot 20261204.csv" (SysAid folder).

Run on Prod (P21). No INSERT, so the counter rule does not apply. The audit trigger
t_supplier_audit_trail_1333_u fires on UPDATE, so the change is recorded.
*/
USE P21;
GO

-- 1. BEFORE: expect exactly 1 row, delete_flag Y, buyer_id 1045
SELECT supplier_id, supplier_name, delete_flag, buyer_id, last_maintained_by, date_last_modified
FROM dbo.supplier
WHERE supplier_id = 2000769;

-- 2. UPDATE (one row, guarded - rolls back if anything but 1 row would change)
BEGIN TRANSACTION;

UPDATE dbo.supplier
SET    buyer_id           = NULL,
       date_last_modified = GETDATE(),
       last_maintained_by = SYSTEM_USER
WHERE  supplier_id = 2000769
  AND  buyer_id    = 1045;          -- only if still Anthony Basic

IF @@ROWCOUNT <> 1
BEGIN
    ROLLBACK TRANSACTION;
    RAISERROR('Expected 1 row, updated a different count - rolled back, nothing changed.', 16, 1);
END
ELSE
BEGIN
    COMMIT TRANSACTION;
    PRINT 'Committed: supplier 2000769 buyer cleared.';
END
GO

-- 3. AFTER: expect buyer_id NULL
SELECT supplier_id, supplier_name, delete_flag, buyer_id, last_maintained_by, date_last_modified
FROM dbo.supplier
WHERE supplier_id = 2000769;

-- 4. Whole ticket: only 3000776 (Amy Dierks 30754) and 2000704 (Jenny Tiehen 29998) should have a buyer.
--    (Run after the update; expect 2 rows.)
SELECT supplier_id, supplier_name, buyer_id
FROM dbo.supplier
WHERE buyer_id IS NOT NULL
  AND supplier_id IN (3000776, 2000704);

/* ROLLBACK (only if needed):
UPDATE dbo.supplier SET buyer_id = 1045, date_last_modified = GETDATE(), last_maintained_by = SYSTEM_USER
WHERE supplier_id = 2000769;
*/
