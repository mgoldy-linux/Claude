/* SA 61141 - how widespread is "lot header <> lot_bin_xref"? READ-ONLY, run on PROD (or DW for a night-old view).
   Two items at loc 342 (CBVEWH5773, CBT900876E) had the lot header short of the bins. This lists every
   item/lot at @loc where the header on hand differs from the bin total, with the value gap for lot-cost items
   (the extended rebuild moves inventory VALUE for those and posts no GL entry).
   Section 1 = summary, section 2 = detail. Change @loc to scan another location (or set NULL for all - slow). */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @loc decimal(19,0) = 342;

IF OBJECT_ID('tempdb..#gap') IS NOT NULL DROP TABLE #gap;

;WITH bins AS (
    SELECT x.inv_mast_uid, x.location_id, x.lot_cd, SUM(x.qty_linked) AS bin_on_hand, SUM(x.qty_allocated) AS bin_alloc
    FROM dbo.lot_bin_xref x
    WHERE (@loc IS NULL OR x.location_id = @loc)
    GROUP BY x.inv_mast_uid, x.location_id, x.lot_cd
    HAVING SUM(x.qty_linked) <> 0 OR SUM(x.qty_allocated) <> 0
), hdr AS (
    SELECT l.inv_mast_uid, l.location_id, l.lot, l.qty_on_hand, l.qty_allocated, l.sku_cost
    FROM dbo.lot l
    WHERE (@loc IS NULL OR l.location_id = @loc)
      AND (l.qty_on_hand <> 0 OR l.qty_allocated <> 0)
)
SELECT COALESCE(b.inv_mast_uid, h.inv_mast_uid) AS inv_mast_uid,
       COALESCE(b.location_id, h.location_id)   AS location_id,
       COALESCE(b.lot_cd, h.lot)                AS lot,
       h.qty_on_hand   AS hdr_on_hand,  b.bin_on_hand,
       h.qty_allocated AS hdr_alloc,    b.bin_alloc,
       ISNULL(b.bin_on_hand,0) - ISNULL(h.qty_on_hand,0) AS on_hand_gap,
       h.sku_cost
INTO #gap
FROM bins b
FULL JOIN hdr h ON h.inv_mast_uid = b.inv_mast_uid AND h.location_id = b.location_id AND h.lot = b.lot_cd
WHERE ISNULL(b.bin_on_hand,0) <> ISNULL(h.qty_on_hand,0);

/* 1) summary */
SELECT g.location_id,
       COUNT(*)                                        AS mismatched_lots,
       COUNT(DISTINCT g.inv_mast_uid)                  AS items,
       SUM(CASE WHEN g.on_hand_gap > 0 THEN 1 ELSE 0 END) AS header_LOW,
       SUM(CASE WHEN g.on_hand_gap < 0 THEN 1 ELSE 0 END) AS header_HIGH,
       SUM(CASE WHEN iml.use_lot_cost_as_inventory_cost = 'Y' THEN 1 ELSE 0 END) AS lot_cost_lots,
       SUM(CASE WHEN iml.use_lot_cost_as_inventory_cost = 'Y' THEN g.on_hand_gap * ISNULL(g.sku_cost, il.moving_average_cost) END) AS est_value_gap_lot_cost
FROM #gap g
LEFT JOIN dbo.inv_mast_lot iml ON iml.inv_mast_uid = g.inv_mast_uid
LEFT JOIN dbo.inv_loc il ON il.inv_mast_uid = g.inv_mast_uid AND il.location_id = g.location_id
GROUP BY g.location_id ORDER BY g.location_id;

/* 2) detail, biggest value gap first. hdr_on_hand NULL = no lot header row (or zero) at all */
SELECT TOP (200) im.item_id, g.location_id, g.lot, g.hdr_on_hand, g.bin_on_hand, g.on_hand_gap,
       g.hdr_alloc, g.bin_alloc,
       COALESCE(iml.use_lot_cost_as_inventory_cost, 'N') AS lot_cost_flag,
       g.on_hand_gap * ISNULL(g.sku_cost, il.moving_average_cost) AS est_value_gap
FROM #gap g
JOIN dbo.inv_mast im ON im.inv_mast_uid = g.inv_mast_uid
LEFT JOIN dbo.inv_mast_lot iml ON iml.inv_mast_uid = g.inv_mast_uid
LEFT JOIN dbo.inv_loc il ON il.inv_mast_uid = g.inv_mast_uid AND il.location_id = g.location_id
ORDER BY ABS(g.on_hand_gap * ISNULL(g.sku_cost, il.moving_average_cost)) DESC;
