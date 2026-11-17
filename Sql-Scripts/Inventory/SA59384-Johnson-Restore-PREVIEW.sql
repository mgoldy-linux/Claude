/*
  SA 59384 - restore preview.  READ-ONLY - this script contains NO UPDATE/INSERT/DELETE.
  Shows what a restore would change and what must be checked first. Nothing is changed.
  Run on Prod for same-day values (DW = last night's restore). No kb_/js_/ds_ objects.

  Plan being previewed (needs Jossy's OK before any write):
    A. JOHFM18209: inv_bin H15A/H18A back to 764.80 each (bins -> on-hand 3078.32) and the VIETNAM lot link back to 764.80.
    B. JOHPHS17806 / JOHVTWPCASP23801: raise lot_bin_xref.qty_linked on the zeroed bins so link = bin quantity.
    C. Then confirm lot header (lot.qty_on_hand) = SUM(lot_bin_xref.qty_linked) per lot; if not, extended rebuild per item/location.
  ROOT CAUSE FOUND (DW 11/17): every link the nightly job zeroed has a lot code with a LEADING SPACE (' VIETNAM',
  ' MALAYSIA',' THAILAND', 8-9 bytes) that matches no lot record, while the real lots are 'VIETNAM' etc. The nightly job
  (p21_rebuild_zero_lot_bin / dbo) zeroes links whose lot does not exist. So restoring the link onto the SPACE-PADDED row
  would be zeroed again tonight - the restore must put the quantity on the exact lot code (no space). Where the space comes
  from at receipt is NOT established (rows created by TDOERR / dbo at receipt time).
  Why not a rebuild: the 11/16 rebuild zeroed H15A/H18A (it follows the zeroed lot link). The audited before-values are exact.
*/
USE P21;
SET NOCOUNT ON;

DECLARE @loc decimal(19,0) = 342;

-- Bins to restore (from inv_bin_audit / lot_bin_xref_audit before-values)
DECLARE @t TABLE (inv_mast_uid int, item_id varchar(40), bin varchar(20), lot_cd varchar(40), expected_link decimal(19,4));
INSERT @t VALUES
 (125796,'JOHFM18209','H15A','VIETNAM',764.80),
 (125796,'JOHFM18209','H18A','VIETNAM',764.80),
 (125804,'JOHPHS17806','H13C','MALAYSIA',963.60),
 (125804,'JOHPHS17806','H14C','MALAYSIA',963.60),
 (154459,'JOHVTWPCASP23801','H22C','THAILAND',1029.16),
 (154459,'JOHVTWPCASP23801','H9A','THAILAND',1029.16),
 (154459,'JOHVTWPCASP23801','H5E','THAILAND',1029.16);

-- A/B. Current vs restored values, per bin. Multiple lot rows in one bin = look before touching.
SELECT t.item_id, t.bin, t.lot_cd,
       ib.quantity                          AS inv_bin_now,
       CASE WHEN t.item_id='JOHFM18209' THEN 764.80 ELSE ib.quantity END AS inv_bin_after_restore,
       x.qty_linked                         AS lot_link_now,
       t.expected_link                      AS lot_link_after_restore,
       x.qty_allocated                      AS lot_link_allocated,
       (SELECT COUNT(*) FROM lot_bin_xref z WHERE z.inv_mast_uid=t.inv_mast_uid AND z.location_id=@loc AND z.bin_cd=t.bin) AS lot_rows_in_bin,
       (SELECT SUM(z.qty_linked) FROM lot_bin_xref z WHERE z.inv_mast_uid=t.inv_mast_uid AND z.location_id=@loc AND z.bin_cd=t.bin) AS all_lots_link_in_bin
FROM @t t
LEFT JOIN inv_bin ib       ON ib.inv_mast_uid=t.inv_mast_uid AND ib.location_id=@loc AND ib.bin=t.bin
LEFT JOIN lot_bin_xref x   ON x.inv_mast_uid=t.inv_mast_uid AND x.location_id=@loc AND x.bin_cd=t.bin AND LTRIM(RTRIM(x.lot_cd))=t.lot_cd
                              AND x.lot_cd = t.lot_cd   -- exact (no-space) row only; NULL = only a space-padded row exists
ORDER BY t.item_id, t.bin;

-- After the restore, bin sum must equal on-hand for each item (JOHFM18209 is the one that is short today)
SELECT t.item_id, l.qty_on_hand,
       bins.bin_sum AS bin_sum_now,
       bins.bin_sum + CASE WHEN t.item_id='JOHFM18209' THEN 1529.60 ELSE 0 END AS bin_sum_after_restore
FROM (SELECT DISTINCT inv_mast_uid, item_id FROM @t) t
JOIN inv_loc l ON l.inv_mast_uid=t.inv_mast_uid AND l.location_id=@loc
CROSS APPLY (SELECT SUM(quantity) bin_sum FROM inv_bin b WHERE b.inv_mast_uid=t.inv_mast_uid AND b.location_id=@loc) bins;

-- C. Lot header vs lot-bin links, for the lots involved (header = lot.qty_on_hand)
SELECT t.item_id, lt.lot AS lot_cd, lt.qty_on_hand AS lot_header_now,
       (SELECT SUM(x.qty_linked) FROM lot_bin_xref x WHERE x.inv_mast_uid=lt.inv_mast_uid AND x.location_id=lt.location_id AND x.lot_cd=lt.lot) AS links_now,
       (SELECT SUM(b.quantity) FROM inv_bin b WHERE b.inv_mast_uid=lt.inv_mast_uid AND b.location_id=lt.location_id
          AND b.bin IN (SELECT x.bin_cd FROM lot_bin_xref x WHERE x.inv_mast_uid=lt.inv_mast_uid AND x.location_id=lt.location_id AND x.lot_cd=lt.lot)) AS bins_holding_this_lot_now
FROM (SELECT DISTINCT inv_mast_uid, item_id, lot_cd FROM @t) t
JOIN lot lt ON lt.inv_mast_uid=t.inv_mast_uid AND lt.location_id=@loc AND lt.lot=t.lot_cd;

-- D. The space-padded lot rows themselves (what the nightly job zeroes), for the target bins
SELECT im.item_id, x.bin_cd, '['+x.lot_cd+']' AS lot_cd_as_stored, DATALENGTH(x.lot_cd) AS bytes, x.qty_linked, x.last_maintained_by, x.date_created
FROM lot_bin_xref x JOIN inv_mast im ON im.inv_mast_uid=x.inv_mast_uid
WHERE x.location_id=@loc AND x.inv_mast_uid IN (SELECT inv_mast_uid FROM @t)
  AND x.bin_cd IN (SELECT bin FROM @t) AND x.lot_cd<>LTRIM(RTRIM(x.lot_cd));

-- E. MORE CASES: every lot-bin link with a space-padded lot code, all locations, where the bin holds stock
--    (the nightly job will zero these links; 'at risk' = bin quantity with no good link)
SELECT x.location_id AS loc, im.item_id, x.bin_cd, '['+x.lot_cd+']' AS lot_cd_as_stored, x.qty_linked, ib.quantity AS bin_qty,
       CASE WHEN EXISTS (SELECT 1 FROM lot lt WHERE lt.inv_mast_uid=x.inv_mast_uid AND lt.location_id=x.location_id AND lt.lot=x.lot_cd) THEN 'Y' ELSE 'N' END AS exact_lot_exists,
       x.last_maintained_by, x.date_created
FROM lot_bin_xref x
JOIN inv_mast im ON im.inv_mast_uid=x.inv_mast_uid
JOIN inv_bin ib ON ib.inv_mast_uid=x.inv_mast_uid AND ib.location_id=x.location_id AND ib.bin=x.bin_cd AND ib.quantity>0
WHERE x.lot_cd<>LTRIM(RTRIM(x.lot_cd))
ORDER BY x.location_id, im.item_id, x.bin_cd;
