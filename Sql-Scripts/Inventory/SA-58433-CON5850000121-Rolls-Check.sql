-- SA 58433: Teresa Doerr (TSF) - rolls 15078042 and 16015067 of CON5850000121 in bin L12B cannot be moved or written off.
-- READ-ONLY. Run in SSMS on P21 (Prod) AFTER Rebuild Inventory Quantities. Run it each time you change something.
-- Column names are taken from Sql-Scripts\Inventory\SA-54033-rebuild-verify.sql (same lot / lot_bin_xref / inv_bin tables).
-- Roll numbers are assumed to be lot IDs (lot.lot / lot_bin_xref.lot_cd) - section 3 checks that; if it returns nothing, the roll# is stored elsewhere.
USE P21;
SET NOCOUNT ON;

DECLARE @item varchar(40) = 'CON5850000121';
DECLARE @uid int = (SELECT inv_mast_uid FROM dbo.inv_mast WITH (NOLOCK) WHERE item_id = @item);
SELECT @item AS item_id, @uid AS inv_mast_uid;   -- NULL = item id not found

-- 1) Quantities must agree per location: inv_loc = inv_bin = lot_bin_xref = lot (lot shortfall = the thing the extended rebuild fixes)
SELECT il.location_id,
       il.qty_on_hand   AS inv_loc_oh,
       il.qty_allocated AS inv_loc_alloc,
       (SELECT SUM(quantity)   FROM dbo.inv_bin      b WITH (NOLOCK) WHERE b.inv_mast_uid = il.inv_mast_uid AND b.location_id = il.location_id) AS inv_bin_sum,
       (SELECT SUM(qty_linked) FROM dbo.lot_bin_xref x WITH (NOLOCK) WHERE x.inv_mast_uid = il.inv_mast_uid AND x.location_id = il.location_id) AS xref_sum,
       (SELECT SUM(qty_on_hand) FROM dbo.lot        l WITH (NOLOCK) WHERE l.inv_mast_uid = il.inv_mast_uid AND l.location_id = il.location_id) AS lot_sum
FROM dbo.inv_loc il WITH (NOLOCK)
WHERE il.inv_mast_uid = @uid
ORDER BY il.location_id;

-- 2) The lot rows and their bin links, everything in bin L12B (any location) plus the two rolls
SELECT l.location_id, l.lot, l.qty_on_hand AS lot_oh, l.qty_allocated AS lot_alloc,
       x.bin_cd, x.qty_linked, x.qty_allocated AS xref_alloc,
       b.pick_locked_flag, b.put_locked_flag, ib.quantity AS inv_bin_qty, ib.row_status_flag
FROM dbo.lot l WITH (NOLOCK)
LEFT JOIN dbo.lot_bin_xref x WITH (NOLOCK) ON x.inv_mast_uid = l.inv_mast_uid AND x.location_id = l.location_id AND x.lot_cd = l.lot
LEFT JOIN dbo.bin b          WITH (NOLOCK) ON b.location_id = x.location_id AND b.bin_id = x.bin_cd
LEFT JOIN dbo.inv_bin ib     WITH (NOLOCK) ON ib.inv_mast_uid = x.inv_mast_uid AND ib.location_id = x.location_id AND ib.bin = x.bin_cd
WHERE l.inv_mast_uid = @uid
  AND (l.lot IN ('15078042','16015067') OR x.bin_cd = 'L12B')
ORDER BY l.location_id, x.bin_cd, l.lot;

-- 3) Are the roll numbers lot IDs at all? (leading/trailing spaces in a lot id are a known data trap - this uses LIKE)
SELECT location_id, lot, '[' + lot + ']' AS lot_bracketed, LEN(lot) AS len_lot, DATALENGTH(lot) AS bytes_lot, qty_on_hand
FROM dbo.lot WITH (NOLOCK)
WHERE inv_mast_uid = @uid AND (lot LIKE '%15078042%' OR lot LIKE '%16015067%');

-- 4) Open order lines / transfers holding an allocation on this item (what would block a move or write-off)
SELECT ol.order_no, ol.oe_line_uid, ol.source_loc_id, ol.qty_ordered, ol.qty_allocated, ol.complete, ol.delete_flag
FROM dbo.oe_line ol WITH (NOLOCK)
WHERE ol.inv_mast_uid = @uid AND ol.complete = 'N' AND ol.delete_flag = 'N' AND ol.qty_allocated > 0;

-- READ: for the two rolls, lot_oh > 0 and lot_oh = qty_linked = inv_bin_qty is healthy. pick_locked_flag Y, row_status_flag <> 1037,
-- or alloc > 0 explains "can't move or write off". Nothing here changes data; if a mismatch remains after the extended rebuild
-- (both boxes ticked, 2-3 passes), come back before changing any row by SQL.
