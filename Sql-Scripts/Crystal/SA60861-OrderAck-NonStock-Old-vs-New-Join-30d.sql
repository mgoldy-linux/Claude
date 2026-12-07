-- SA 60861: compare the Order Ack Non-Stock flag, OLD join vs NEW join, over the last 30 days of orders.
--   OLD = inv_loc at p21_view_ord_ack_line.location_id (what is live today)
--   NEW = inv_loc at oe_line.ship_loc_id               (proposed fix)
-- READ-ONLY. Run in SSMS on Prod or the DW (asdwdb01.ahi.local / P21; DW = as of last night's restore).
-- Only lines where the two differ, or where NEW has no usable ship_loc_id, are listed in result 2.

DECLARE @days int = 30;

IF OBJECT_ID('tempdb..#cmp') IS NOT NULL DROP TABLE #cmp;

SELECT v.header_number,
       v.line_number,
       v.item_id,
       v.location_id      AS old_location_id,
       ol.ship_loc_id     AS new_location_id,
       il_old.stockable   AS old_stockable,
       il_new.stockable   AS new_stockable
INTO #cmp
FROM p21_view_ord_ack_line v
INNER JOIN oe_hdr  oh ON oh.order_no   = v.order_no
INNER JOIN oe_line ol ON ol.oe_line_uid = v.oe_line_uid
LEFT JOIN inv_loc il_old ON il_old.inv_mast_uid = ol.inv_mast_uid AND il_old.location_id = v.location_id
LEFT JOIN inv_loc il_new ON il_new.inv_mast_uid = ol.inv_mast_uid AND il_new.location_id = ol.ship_loc_id
WHERE oh.order_date >= DATEADD(DAY, -@days, CAST(GETDATE() AS date))
  AND ol.detail_type <> 3;

-- 1) Summary: how many lines change label
SELECT COUNT(*)                                                                         AS lines_checked,
       SUM(CASE WHEN ISNULL(old_stockable,'?') <> ISNULL(new_stockable,'?') THEN 1 ELSE 0 END) AS lines_flag_changes,
       SUM(CASE WHEN old_stockable = 'N' AND new_stockable = 'Y' THEN 1 ELSE 0 END)    AS nonstock_label_removed,   -- the SA 60861 case
       SUM(CASE WHEN old_stockable = 'Y' AND new_stockable = 'N' THEN 1 ELSE 0 END)    AS nonstock_label_added,     -- review these
       SUM(CASE WHEN new_location_id IS NULL OR new_location_id = 0 OR new_stockable IS NULL THEN 1 ELSE 0 END) AS new_join_no_row  -- would be NULL on the form
FROM #cmp;

-- 2) The differing / suspect lines
SELECT *
FROM #cmp
WHERE ISNULL(old_stockable,'?') <> ISNULL(new_stockable,'?')
   OR new_location_id IS NULL OR new_location_id = 0 OR new_stockable IS NULL
ORDER BY header_number, line_number;
