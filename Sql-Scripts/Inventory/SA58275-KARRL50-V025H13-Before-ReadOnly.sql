/*
  SA 58275 - KARRL50 @ loc 342, lot V025H13: "before rebuild" snapshot.  READ-ONLY.  No kb_/js_/ds_ objects.
  Run on Prod (p21.allsurfaces.com / P21) - same-day data.  Save the output with the ticket.
  Header 4608 SF, bins 0 (checked 11/18); Teresa confirmed none on the shelf.
*/
USE P21;
SET NOCOUNT ON;
DECLARE @loc decimal(19,0) = 342, @item varchar(40) = 'KARRL50', @lot varchar(40) = 'V025H13';

-- 1. Everything on the lot row (header qty + whatever cost columns this build has)
SELECT lt.*
FROM lot lt JOIN inv_mast im ON im.inv_mast_uid = lt.inv_mast_uid
WHERE im.item_id = @item AND lt.location_id = @loc AND lt.lot = @lot;

-- 2. Which lot / cost tables carry a cost column (use to find the lot cost if step 1 has none)
SELECT t.name AS tbl, c.name AS col
FROM sys.tables t JOIN sys.columns c ON c.object_id = t.object_id
WHERE (t.name LIKE 'lot%' OR t.name LIKE '%lot_cost%') AND c.name LIKE '%cost%'
ORDER BY t.name, c.column_id;

-- 3. Bins + links for the lot (expect none)
SELECT 'bin'  AS src, b.bin AS bin_cd, b.quantity AS qty
FROM inv_bin b JOIN inv_mast im ON im.inv_mast_uid = b.inv_mast_uid
WHERE im.item_id = @item AND b.location_id = @loc AND b.quantity <> 0
UNION ALL
SELECT 'link', x.bin_cd, x.qty_linked
FROM lot_bin_xref x JOIN inv_mast im ON im.inv_mast_uid = x.inv_mast_uid
WHERE im.item_id = @item AND x.location_id = @loc AND x.lot_cd = @lot;

-- 4. inv_loc on-hand vs bin sum for the item (should agree; if not, the rebuild also touches inv_loc)
SELECT l.qty_on_hand, ISNULL(b.bin_sum,0) AS bin_sum
FROM inv_loc l JOIN inv_mast im ON im.inv_mast_uid = l.inv_mast_uid
OUTER APPLY (SELECT SUM(quantity) AS bin_sum FROM inv_bin x WHERE x.inv_mast_uid = l.inv_mast_uid AND x.location_id = l.location_id) b
WHERE im.item_id = @item AND l.location_id = @loc;

-- 5. Open orders / transfers holding the lot (who will hit the stale header before the rebuild)
-- columns first (no guessing); then fill in the lot column name below and run the second SELECT
SELECT c.name AS col, ty.name AS typ FROM sys.columns c JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.document_line_lot') ORDER BY c.column_id;
-- Documents holding V025H13 (lot_uid 305334, confirmed 11/18). Lot allocated qty = 1044 SF, so some are open.
SELECT dl.document_type, dl.document_no, dl.line_no, dl.sub_line_no, dl.lot_cd, dl.qty_to_change, dl.qty_applied,
       dl.date_created, dl.last_maintained_by
FROM document_line_lot dl
WHERE dl.lot_uid = 305334
ORDER BY dl.date_created DESC;
