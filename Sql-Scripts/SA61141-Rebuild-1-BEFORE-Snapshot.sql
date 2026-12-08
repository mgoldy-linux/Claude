/* SA 61141 - BEFORE snapshot. READ-ONLY on P21 data. Run on PROD, in SSMS, BEFORE Rebuild Inventory Quantities.
   Item CBVEWH5773 (inv_mast_uid 127844), location 342.

   IMPORTANT: this stores the snapshot in a GLOBAL TEMP table (##SA61141_snap). It survives only while this SSMS
   query window/connection stays open. Run script 2 (AFTER) from the SAME window/connection. As a backup the
   snapshot is also printed as a result set - paste it into the ticket notes / Work-Log so it outlives the session.
   Nothing permanent is created in the P21 database. */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @uid int = 127844, @loc decimal(19,0) = 342;

IF OBJECT_ID('tempdb..##SA61141_snap') IS NOT NULL DROP TABLE ##SA61141_snap;
CREATE TABLE ##SA61141_snap (
    phase         varchar(6)    NOT NULL,   -- BEFORE / AFTER
    taken_at      datetime      NOT NULL DEFAULT GETDATE(),
    src           varchar(20)   NOT NULL,   -- inv_loc / lot / lot_bin_xref
    k             varchar(60)   NOT NULL,   -- lot id or bin
    qty_on_hand   decimal(19,6) NULL,       -- inv_loc/lot on hand; lot_bin_xref qty_linked
    qty_allocated decimal(19,6) NULL,
    cost          decimal(19,6) NULL,       -- inv_loc moving avg cost / lot sku_cost
    modified_by   varchar(60)   NULL,
    modified_at   datetime      NULL
);

INSERT ##SA61141_snap (phase, src, k, qty_on_hand, qty_allocated, cost, modified_by, modified_at)
SELECT 'BEFORE', 'inv_loc', CONVERT(varchar(10), il.location_id), il.qty_on_hand, il.qty_allocated,
       il.moving_average_cost, il.last_maintained_by, il.date_last_modified
FROM dbo.inv_loc il WHERE il.inv_mast_uid = @uid AND il.location_id = @loc;

INSERT ##SA61141_snap (phase, src, k, qty_on_hand, qty_allocated, cost, modified_by, modified_at)
SELECT 'BEFORE', 'lot', l.lot, l.qty_on_hand, l.qty_allocated, l.sku_cost, l.last_maintained_by, l.date_last_modified
FROM dbo.lot l WHERE l.inv_mast_uid = @uid AND l.location_id = @loc;

INSERT ##SA61141_snap (phase, src, k, qty_on_hand, qty_allocated)
SELECT 'BEFORE', 'lot_bin_xref', x.lot_cd + '/' + x.bin_cd, x.qty_linked, x.qty_allocated
FROM dbo.lot_bin_xref x
WHERE x.inv_mast_uid = @uid AND x.location_id = @loc AND (x.qty_linked <> 0 OR x.qty_allocated <> 0);

/* lot-cost flag: Y means the rebuild can change inventory VALUE (no GL entry) - read this before you click Save */
SELECT im.item_id, COALESCE(iml.use_lot_cost_as_inventory_cost, 'N') AS lot_cost_flag, im.track_lots
FROM dbo.inv_mast im
LEFT JOIN dbo.inv_mast_lot iml ON iml.inv_mast_uid = im.inv_mast_uid
WHERE im.inv_mast_uid = @uid;

/* the snapshot itself - copy/paste this */
SELECT phase, taken_at, src, k, qty_on_hand, qty_allocated, cost, modified_by, modified_at
FROM ##SA61141_snap WHERE phase = 'BEFORE' ORDER BY src, k;

/* the number that matters: lot-level free qty vs bin-level free qty (expect 0 vs 584.273 before) */
SELECT (SELECT SUM(qty_on_hand - qty_allocated) FROM ##SA61141_snap WHERE phase='BEFORE' AND src='lot')          AS lot_free_sf,
       (SELECT SUM(qty_on_hand - qty_allocated) FROM ##SA61141_snap WHERE phase='BEFORE' AND src='lot_bin_xref') AS bin_free_sf;

/* high-water marks so script 2 can list ONLY value-rebuild rows created after this point (if any) */
SELECT MAX(lot_bin_xref_audit_uid) AS audit_hwm FROM dbo.lot_bin_xref_audit WHERE inv_mast_uid = @uid;
