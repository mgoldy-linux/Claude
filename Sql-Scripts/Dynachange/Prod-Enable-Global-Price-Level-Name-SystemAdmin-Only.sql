/*
  PROD ONLY: database P21 on P21.allsurfaces.com - NOT BRR, NOT Dev.
  Prep for Prod go-live (2027): make ufc_price_page_ud_global_price_level_name and
  ufc_price_book_ud_global_price_level_name writable by the Transaction API (Zilliant).
  Approval received from IT/Matt (per Mark, 2026-12-09).

  Change: protect 1 -> 0 on the System Admin (role 18) R rows only:
    custom_objects_uid 3056  Price Page  screen_sales_price_page_strategic_add_dt_system admin
    custom_objects_uid 2050  Price Book  screen_sales_price_book_maintenance_system admin
  Prod uids confirmed by read-only query 2026-12-09 (same as BRR). Prod has 10 R rows, all protect 1,
  no W rows. All other roles (ALL 1, Management 14, Vendor Maint 31, Marketing 22) stay protected.

  After COMMIT: recycle the Prod uiserver0 pool with Tony (UI server caches at startup), then get a NEW
  token. Pool name not confirmed. The DB change does nothing for the API until the recycle.
  Revert = run the bottom block (sets protect back to 1).
  The transaction closes itself (COMMIT or ROLLBACK) - no open transaction is left behind.
*/
USE P21;
SET NOCOUNT ON;

-- @@SERVERNAME is the real instance name, not the P21.allsurfaces.com DNS alias, so don't test it - just show it.
IF DB_NAME() <> 'P21' BEGIN RAISERROR('Wrong database - stop. Expected P21.',16,1); RETURN; END
SELECT connected_server = @@SERVERNAME, db = DB_NAME();   -- confirm this is the Prod instance before the update

PRINT '--- BEFORE ---';
SELECT d.custom_objects_uid, co.version_id, co.role_id, d.object_name, d.attribute_value AS protect
FROM custom_objects_detail d JOIN custom_objects co ON co.custom_objects_uid = d.custom_objects_uid
WHERE d.attribute_name = 'protect'
  AND d.object_name IN ('ufc_price_page_ud_global_price_level_name','ufc_price_book_ud_global_price_level_name')
ORDER BY d.object_name, co.role_id;

BEGIN TRAN;

UPDATE d SET attribute_value = '0'
FROM custom_objects_detail d
JOIN custom_objects co ON co.custom_objects_uid = d.custom_objects_uid
WHERE d.attribute_name = 'protect'
  AND co.role_id = 18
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
