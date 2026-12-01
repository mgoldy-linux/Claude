/*
  P21BusinessRules ONLY (SQL host P21Dev.allsurfaces.com) - NOT Prod, NOT Dev.
  Zilliant request 2026-12-01: make ufc_price_page_ud_global_price_level_name and
  ufc_price_book_ud_global_price_level_name writable by the Transaction API on BRR.

  Change: protect 1 -> 0 on the System Admin (role 18) R rows only:
    custom_objects_uid 3056  Price Page  screen_sales_price_page_strategic_add_dt_system admin
    custom_objects_uid 2050  Price Book  screen_sales_price_book_maintenance_system admin
  All other roles stay protected (role ALL must still fail - negative test).
  BRR has R rows only (no W rows). This is the same state proven 2026-10-21 and re-protected after.

  After COMMIT: recycle the uiserver pool for port 3444 (UI server caches at startup), get a NEW token.
  Revert = run the bottom block (sets protect back to 1).
  The transaction closes itself (COMMIT or ROLLBACK) - no open transaction is left behind.
*/
USE P21BusinessRules;
SET NOCOUNT ON;

IF DB_NAME() <> 'P21BusinessRules' BEGIN RAISERROR('Wrong database - stop.',16,1); RETURN; END

PRINT '--- BEFORE ---';
SELECT d.custom_objects_uid, co.version_id, d.object_name, d.attribute_name, d.attribute_value
FROM custom_objects_detail d JOIN custom_objects co ON co.custom_objects_uid = d.custom_objects_uid
WHERE d.attribute_name = 'protect'
  AND d.object_name IN ('ufc_price_page_ud_global_price_level_name','ufc_price_book_ud_global_price_level_name')
ORDER BY d.object_name, d.custom_objects_uid;

BEGIN TRAN;

UPDATE d SET attribute_value = '0'
FROM custom_objects_detail d
WHERE d.attribute_name = 'protect'
  AND ( (d.custom_objects_uid = 3056 AND d.object_name = 'ufc_price_page_ud_global_price_level_name')
     OR (d.custom_objects_uid = 2050 AND d.object_name = 'ufc_price_book_ud_global_price_level_name') );

IF @@ROWCOUNT = 2
BEGIN
    COMMIT TRAN;
    PRINT 'COMMITTED: 2 rows updated.';
END
ELSE
BEGIN
    ROLLBACK TRAN;
    PRINT 'ROLLED BACK: expected exactly 2 rows.';
END

PRINT '--- AFTER ---';
SELECT d.custom_objects_uid, co.version_id, co.role_id, d.object_name, d.attribute_value AS protect
FROM custom_objects_detail d JOIN custom_objects co ON co.custom_objects_uid = d.custom_objects_uid
WHERE d.attribute_name = 'protect'
  AND d.object_name IN ('ufc_price_page_ud_global_price_level_name','ufc_price_book_ud_global_price_level_name')
ORDER BY d.object_name, co.role_id;
SELECT open_txns = @@TRANCOUNT;   -- must be 0

/* REVERT (run only if backing out):
UPDATE d SET attribute_value = '1'
FROM custom_objects_detail d
WHERE d.attribute_name = 'protect'
  AND ( (d.custom_objects_uid = 3056 AND d.object_name = 'ufc_price_page_ud_global_price_level_name')
     OR (d.custom_objects_uid = 2050 AND d.object_name = 'ufc_price_book_ud_global_price_level_name') );
*/
