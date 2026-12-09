/* SA 61141 follow-up (Teresa 12/9): item CBT900876E will not commit on order 6304274.
   Same symptom as CBVEWH5773? READ-ONLY, run on PROD, sections one at a time.
   Test: is the lot header (lot.qty_on_hand - qty_allocated) lower than the bins (lot_bin_xref free)? */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @item varchar(40) = 'CBT900876E', @order varchar(10) = '6304274';
DECLARE @uid int = (SELECT inv_mast_uid FROM dbo.inv_mast WHERE item_id = @item);
SELECT @uid AS inv_mast_uid;

/* 1) the order line(s) for this item - note ship_loc_id, that is the location to compare */
SELECT ol.order_no, ol.line_no, ol.ship_loc_id, ol.qty_ordered, ol.qty_allocated, ol.unit_of_measure, ol.complete, ol.cancel_flag
FROM dbo.oe_line ol WHERE ol.order_no = @order AND ol.inv_mast_uid = @uid;

/* 2) item flags: lot tracked? lot-cost flag (Y = a rebuild changes inventory value, no GL entry) */
SELECT im.item_id, im.track_lots, COALESCE(iml.use_lot_cost_as_inventory_cost, 'N') AS lot_cost_flag
FROM dbo.inv_mast im LEFT JOIN dbo.inv_mast_lot iml ON iml.inv_mast_uid = im.inv_mast_uid
WHERE im.inv_mast_uid = @uid;

/* 3) per location: inv_loc vs lot header vs bins. The three on-hand numbers should agree and free should agree. */
SELECT il.location_id,
       il.qty_on_hand  AS inv_loc_on_hand,  il.qty_allocated AS inv_loc_alloc,
       l.lot_on_hand,  l.lot_alloc,   l.lot_on_hand - l.lot_alloc AS lot_free,
       b.bin_linked,   b.bin_alloc,   b.bin_linked - b.bin_alloc  AS bin_free,
       CASE WHEN ISNULL(l.lot_on_hand,0) <> ISNULL(b.bin_linked,0) THEN '<< LOT HEADER <> BINS' ELSE '' END AS flag
FROM dbo.inv_loc il
OUTER APPLY (SELECT SUM(lt.qty_on_hand) lot_on_hand, SUM(lt.qty_allocated) lot_alloc
             FROM dbo.lot lt WHERE lt.inv_mast_uid = il.inv_mast_uid AND lt.location_id = il.location_id) l
OUTER APPLY (SELECT SUM(x.qty_linked) bin_linked, SUM(x.qty_allocated) bin_alloc
             FROM dbo.lot_bin_xref x WHERE x.inv_mast_uid = il.inv_mast_uid AND x.location_id = il.location_id) b
WHERE il.inv_mast_uid = @uid AND (il.qty_on_hand <> 0 OR il.qty_allocated <> 0 OR l.lot_on_hand <> 0 OR b.bin_linked <> 0)
ORDER BY il.location_id;

/* 4) the lot and bin rows behind it */
SELECT lt.location_id, lt.lot, lt.qty_on_hand, lt.qty_allocated, lt.date_last_modified, lt.last_maintained_by
FROM dbo.lot lt WHERE lt.inv_mast_uid = @uid AND (lt.qty_on_hand <> 0 OR lt.qty_allocated <> 0) ORDER BY lt.location_id, lt.lot;

SELECT x.location_id, x.lot_cd, x.bin_cd, x.qty_linked, x.qty_allocated, x.qty_linked - x.qty_allocated AS free_in_bin
FROM dbo.lot_bin_xref x WHERE x.inv_mast_uid = @uid AND (x.qty_linked <> 0 OR x.qty_allocated <> 0) ORDER BY x.location_id, x.lot_cd, x.bin_cd;

/* 5) what holds the allocation: open pick tickets for this item (ship_quantity 0 = not picked yet) */
SELECT TOP (20) pd.pick_ticket_no, pd.line_number, pd.unit_of_measure, pd.qty_to_pick, pd.ship_quantity, pd.created_by, pd.date_created
FROM dbo.oe_pick_ticket_detail pd WHERE pd.inv_mast_uid = @uid ORDER BY pd.pick_ticket_no DESC;
