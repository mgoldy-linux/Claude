/*
  Loc 342 inventory integrity check.  READ-ONLY - no UPDATE/INSERT/DELETE.  No kb_/js_/ds_ objects.
  Target: Prod p21.allsurfaces.com / P21 for same-day data (DW asdwdb01 = last night's restore).
  Change @loc to check another location.  Born from SA 59384 (leading-space lot codes zeroed by the nightly job).

  Every result set should be EMPTY when the location is healthy.
    1. on-hand vs bin sum            - inv_loc.qty_on_hand <> SUM(inv_bin.quantity)
    2. bins vs lot links             - lot-tracked items: SUM(inv_bin) <> SUM(lot_bin_xref.qty_linked)
    3. lot header vs links           - lot.qty_on_hand <> SUM(lot_bin_xref.qty_linked) for that lot
    4. spaced lot codes              - lot_bin_xref.lot_cd with leading/trailing space (nightly job zeroes it if no lot row matches)
    5. per-bin: bin qty with no/short link - the exact SA 59384 signature (bin holds stock, link is 0)
  Units are SF in the DB (the UI shows cartons).
*/
USE P21;
SET NOCOUNT ON;
DECLARE @loc decimal(19,0) = 342;

-- 1. on-hand vs bin sum
SELECT '1 on-hand vs bins' AS chk, im.item_id, l.qty_on_hand, b.bin_sum, l.qty_on_hand - b.bin_sum AS gap
FROM inv_loc l
JOIN inv_mast im ON im.inv_mast_uid = l.inv_mast_uid
CROSS APPLY (SELECT ISNULL(SUM(quantity),0) AS bin_sum FROM inv_bin b WHERE b.inv_mast_uid=l.inv_mast_uid AND b.location_id=l.location_id) b
WHERE l.location_id = @loc AND ABS(l.qty_on_hand - b.bin_sum) > 0.005
ORDER BY ABS(l.qty_on_hand - b.bin_sum) DESC;

-- 2. bins vs lot links (only items that have lot-bin links at all)
SELECT '2 bins vs lot links' AS chk, im.item_id, b.bin_sum, x.link_sum, b.bin_sum - x.link_sum AS gap
FROM (SELECT inv_mast_uid, SUM(qty_linked) AS link_sum FROM lot_bin_xref WHERE location_id=@loc GROUP BY inv_mast_uid) x
JOIN inv_mast im ON im.inv_mast_uid = x.inv_mast_uid
CROSS APPLY (SELECT ISNULL(SUM(quantity),0) AS bin_sum FROM inv_bin b WHERE b.inv_mast_uid=x.inv_mast_uid AND b.location_id=@loc) b
WHERE ABS(b.bin_sum - x.link_sum) > 0.005
ORDER BY ABS(b.bin_sum - x.link_sum) DESC;

-- 3. lot header vs links
SELECT '3 lot header vs links' AS chk, im.item_id, lt.lot, lt.qty_on_hand AS header, ISNULL(x.link_sum,0) AS links, lt.qty_on_hand - ISNULL(x.link_sum,0) AS gap
FROM lot lt
JOIN inv_mast im ON im.inv_mast_uid = lt.inv_mast_uid
OUTER APPLY (SELECT SUM(qty_linked) AS link_sum FROM lot_bin_xref z WHERE z.inv_mast_uid=lt.inv_mast_uid AND z.location_id=lt.location_id AND z.lot_cd=lt.lot) x
WHERE lt.location_id = @loc AND ABS(lt.qty_on_hand - ISNULL(x.link_sum,0)) > 0.005
ORDER BY ABS(lt.qty_on_hand - ISNULL(x.link_sum,0)) DESC;

-- 4. space-padded lot codes on links; exact_lot_exists = N means the nightly job will zero it
SELECT '4 spaced lot code' AS chk, im.item_id, x.bin_cd, '['+x.lot_cd+']' AS lot_cd_as_stored, x.qty_linked, ib.quantity AS bin_qty,
       CASE WHEN EXISTS (SELECT 1 FROM lot lt WHERE lt.inv_mast_uid=x.inv_mast_uid AND lt.location_id=x.location_id AND lt.lot=x.lot_cd) THEN 'Y' ELSE 'N' END AS exact_lot_exists,
       x.last_maintained_by, x.date_created
FROM lot_bin_xref x
JOIN inv_mast im ON im.inv_mast_uid = x.inv_mast_uid
LEFT JOIN inv_bin ib ON ib.inv_mast_uid=x.inv_mast_uid AND ib.location_id=x.location_id AND ib.bin=x.bin_cd
WHERE x.location_id = @loc AND x.lot_cd <> LTRIM(RTRIM(x.lot_cd))
ORDER BY exact_lot_exists, im.item_id, x.bin_cd;

-- 5. per bin: stock in the bin but the lot links for that bin do not cover it (lot-tracked items only)
SELECT '5 bin without link' AS chk, im.item_id, b.bin, b.quantity AS bin_qty, ISNULL(x.link_sum,0) AS link_in_bin, b.quantity - ISNULL(x.link_sum,0) AS gap
FROM inv_bin b
JOIN inv_mast im ON im.inv_mast_uid = b.inv_mast_uid
OUTER APPLY (SELECT SUM(qty_linked) AS link_sum FROM lot_bin_xref z WHERE z.inv_mast_uid=b.inv_mast_uid AND z.location_id=b.location_id AND z.bin_cd=b.bin) x
WHERE b.location_id = @loc AND b.quantity > 0
  AND EXISTS (SELECT 1 FROM lot_bin_xref y WHERE y.inv_mast_uid=b.inv_mast_uid AND y.location_id=b.location_id)   -- item is lot-tracked
  AND ABS(b.quantity - ISNULL(x.link_sum,0)) > 0.005
ORDER BY ABS(b.quantity - ISNULL(x.link_sum,0)) DESC;
