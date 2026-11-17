/*
  SA 59384 - Johnson restore: APPLY script.  Target: Prod  p21.allsurfaces.com / P21.
  SAFE BY DEFAULT: @commit = 0 runs everything inside a transaction and ROLLS BACK (dry run).
  Set @commit = 1 only after Jossy's OK and after the dry run shows all checks PASS.
  Prod preview (SA59384-Johnson-Restore-PREVIEW.sql) matched the DW on 11/17 08:55.

  What it changes (UPDATEs only - no INSERT, so no counter to check; no inv_tran / GL rows, on-hand unchanged):
    1. inv_bin  JOHFM18209 @342  H15A, H18A : 0 -> 764.80 each   (bins 1548.72 -> 3078.32 = on-hand)
    2. lot_bin_xref  RENAME the space-padded lot code to the real lot and set the link (rows with no exact twin):
         JOHFM18209 H15A ' VIETNAM'->'VIETNAM' 764.80 ; H18A same 764.80
         JOHPHS17806 H13C ' MALAYSIA'->'MALAYSIA' 963.60
         JOHVTWPCASP23801 H22C, H9A ' THAILAND'->'THAILAND' 1029.16 each
    3. lot_bin_xref  ADD to the existing exact row (rename would collide on pk_lot_bin_xref):
         JOHPHS17806 H14C MALAYSIA 280.32 -> 1243.92 ; JOHVTWPCASP23801 H5E THAILAND 1029.16 -> 2058.32
  NOT changed here: lot header (lot.qty_on_hand). After the restore MALAYSIA and THAILAND headers already equal
  their links; JOHFM18209 'VIETNAM' header 841.28 should become 2370.88 (+1529.60) - do that with the extended
  Rebuild Inventory Quantities (item JOHFM18209, loc 342) AFTER checking the lot-cost flag (result set 'lot-cost flag'
  below): for a lot-cost item a header fix changes inventory value with no GL entry (SA 58275) - Jossy decision.
  Keep the 'before' result sets (copy/paste to a file) - that is the rollback record.
  ALSO: the cause (space in the lot code at receipt) is not fixed by this - tonight's receipts can repeat it.
*/
USE P21;
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @commit bit = 0;               -- 0 = dry run (ROLLBACK), 1 = COMMIT
DECLARE @loc decimal(19,0) = 342;
DECLARE @who varchar(30) = 'MGOLDYN';

DECLARE @items TABLE (inv_mast_uid int PRIMARY KEY);
INSERT @items VALUES (125796),(125804),(154459);

-- rows to rename + set (old lot code has a LEADING SPACE)
DECLARE @ren TABLE (inv_mast_uid int, bin varchar(20), old_lot varchar(40), new_lot varchar(40), qty decimal(19,4));
INSERT @ren VALUES
 (125796,'H15A',' VIETNAM', 'VIETNAM', 764.80),
 (125796,'H18A',' VIETNAM', 'VIETNAM', 764.80),
 (125804,'H13C',' MALAYSIA','MALAYSIA',963.60),
 (154459,'H22C',' THAILAND','THAILAND',1029.16),
 (154459,'H9A', ' THAILAND','THAILAND',1029.16);

-- exact rows to increase
DECLARE @add TABLE (inv_mast_uid int, bin varchar(20), lot varchar(40), qty_before decimal(19,4), add_qty decimal(19,4));
INSERT @add VALUES
 (125804,'H14C','MALAYSIA',280.32, 963.60),
 (154459,'H5E', 'THAILAND',1029.16,1029.16);

------------------------------------------------------------------ pre-flight (nothing changed yet)
IF (SELECT COUNT(*) FROM inv_bin WHERE inv_mast_uid=125796 AND location_id=@loc AND bin IN ('H15A','H18A') AND quantity=0 AND qty_allocated=0) <> 2
    THROW 59384, 'PRE-FLIGHT FAIL: inv_bin H15A/H18A are not both 0 - state changed since the preview. Stop.', 1;
IF (SELECT COUNT(*) FROM @ren r JOIN lot_bin_xref x ON x.inv_mast_uid=r.inv_mast_uid AND x.location_id=@loc AND x.bin_cd=r.bin AND x.lot_cd=r.old_lot AND x.qty_linked=0 AND x.qty_allocated=0) <> 5
    THROW 59384, 'PRE-FLIGHT FAIL: expected 5 space-padded lot_bin_xref rows at 0. Stop.', 1;
IF EXISTS (SELECT 1 FROM @ren r JOIN lot_bin_xref x ON x.inv_mast_uid=r.inv_mast_uid AND x.location_id=@loc AND x.bin_cd=r.bin AND x.lot_cd=r.new_lot)
    THROW 59384, 'PRE-FLIGHT FAIL: an exact-lot row already exists where a rename was planned (would violate the key). Stop.', 1;
IF (SELECT COUNT(*) FROM @add a JOIN lot_bin_xref x ON x.inv_mast_uid=a.inv_mast_uid AND x.location_id=@loc AND x.bin_cd=a.bin AND x.lot_cd=a.lot AND x.qty_linked=a.qty_before) <> 2
    THROW 59384, 'PRE-FLIGHT FAIL: exact rows for H14C/H5E are not at the expected quantity. Stop.', 1;
IF (SELECT COUNT(*) FROM @ren r JOIN lot lt ON lt.inv_mast_uid=r.inv_mast_uid AND lt.location_id=@loc AND lt.lot=r.new_lot) <> 5
    THROW 59384, 'PRE-FLIGHT FAIL: the real lot record (no space) is missing for a rename target. Stop.', 1;

------------------------------------------------------------------ BEFORE snapshot (save this output)
SELECT 'BEFORE inv_bin' AS what, im.item_id, b.bin, b.quantity, b.qty_allocated
FROM inv_bin b JOIN inv_mast im ON im.inv_mast_uid=b.inv_mast_uid
WHERE b.location_id=@loc AND b.inv_mast_uid IN (SELECT inv_mast_uid FROM @items)
  AND b.bin IN ('H15A','H18A','H21E','H13C','H14C','H22C','H5E','H9A') ORDER BY 2,3;
SELECT 'BEFORE lot_bin_xref' AS what, im.item_id, x.bin_cd, '['+x.lot_cd+']' AS lot_cd, x.qty_linked, x.qty_allocated, x.lot_bin_xref_uid
FROM lot_bin_xref x JOIN inv_mast im ON im.inv_mast_uid=x.inv_mast_uid
WHERE x.location_id=@loc AND x.inv_mast_uid IN (SELECT inv_mast_uid FROM @items)
  AND x.bin_cd IN ('H15A','H18A','H21E','H13C','H14C','H22C','H5E','H9A') ORDER BY 2,3,4;

------------------------------------------------------------------ apply
BEGIN TRY
  BEGIN TRAN;

  UPDATE inv_bin SET quantity = 764.80, last_maintained_by = @who, date_last_modified = GETDATE()
  WHERE inv_mast_uid=125796 AND location_id=@loc AND bin IN ('H15A','H18A') AND quantity=0;
  IF @@ROWCOUNT <> 2 THROW 59384, 'inv_bin update: expected 2 rows.', 1;

  UPDATE x SET lot_cd = r.new_lot, qty_linked = r.qty, last_maintained_by = @who, date_last_modified = GETDATE()
  FROM lot_bin_xref x JOIN @ren r ON r.inv_mast_uid=x.inv_mast_uid AND x.location_id=@loc AND x.bin_cd=r.bin AND x.lot_cd=r.old_lot AND x.qty_linked=0;
  IF @@ROWCOUNT <> 5 THROW 59384, 'lot_bin_xref rename: expected 5 rows.', 1;

  UPDATE x SET qty_linked = x.qty_linked + a.add_qty, last_maintained_by = @who, date_last_modified = GETDATE()
  FROM lot_bin_xref x JOIN @add a ON a.inv_mast_uid=x.inv_mast_uid AND x.location_id=@loc AND x.bin_cd=a.bin AND x.lot_cd=a.lot AND x.qty_linked=a.qty_before;
  IF @@ROWCOUNT <> 2 THROW 59384, 'lot_bin_xref add: expected 2 rows.', 1;

  -- post-checks (inside the transaction)
  IF EXISTS (SELECT 1 FROM inv_loc l JOIN @items i ON i.inv_mast_uid=l.inv_mast_uid
             WHERE l.location_id=@loc AND ABS(l.qty_on_hand - (SELECT SUM(quantity) FROM inv_bin b WHERE b.inv_mast_uid=l.inv_mast_uid AND b.location_id=@loc)) > 0.005)
      THROW 59384, 'POST-CHECK FAIL: on-hand <> bin sum for an item.', 1;
  IF EXISTS (SELECT 1 FROM inv_bin b WHERE b.location_id=@loc AND b.inv_mast_uid IN (SELECT inv_mast_uid FROM @items)
             AND b.bin IN ('H15A','H18A','H13C','H14C','H22C','H5E','H9A')
             AND ABS(b.quantity - ISNULL((SELECT SUM(x.qty_linked) FROM lot_bin_xref x WHERE x.inv_mast_uid=b.inv_mast_uid AND x.location_id=b.location_id AND x.bin_cd=b.bin AND x.lot_cd IN ('VIETNAM','MALAYSIA','THAILAND')),0)) > 0.005)
      THROW 59384, 'POST-CHECK FAIL: bin quantity <> exact-lot link for a restored bin.', 1;

  SELECT 'AFTER inv_bin' AS what, im.item_id, b.bin, b.quantity
  FROM inv_bin b JOIN inv_mast im ON im.inv_mast_uid=b.inv_mast_uid
  WHERE b.location_id=@loc AND b.inv_mast_uid IN (SELECT inv_mast_uid FROM @items) AND b.bin IN ('H15A','H18A','H13C','H14C','H22C','H5E','H9A') ORDER BY 2,3;
  SELECT 'AFTER lot_bin_xref' AS what, im.item_id, x.bin_cd, '['+x.lot_cd+']' AS lot_cd, x.qty_linked
  FROM lot_bin_xref x JOIN inv_mast im ON im.inv_mast_uid=x.inv_mast_uid
  WHERE x.location_id=@loc AND x.inv_mast_uid IN (SELECT inv_mast_uid FROM @items) AND x.bin_cd IN ('H15A','H18A','H13C','H14C','H22C','H5E','H9A') AND x.qty_linked<>0 ORDER BY 2,3;
  SELECT 'lot header vs links (header fix for VIETNAM still needed)' AS what, lt.lot, lt.qty_on_hand AS header,
         (SELECT SUM(x.qty_linked) FROM lot_bin_xref x WHERE x.inv_mast_uid=lt.inv_mast_uid AND x.location_id=lt.location_id AND x.lot_cd=lt.lot) AS links_after
  FROM lot lt WHERE lt.location_id=@loc AND ((lt.inv_mast_uid=125796 AND lt.lot='VIETNAM') OR (lt.inv_mast_uid=125804 AND lt.lot='MALAYSIA') OR (lt.inv_mast_uid=154459 AND lt.lot='THAILAND'));
  SELECT 'lot-cost flag' AS what, inv_mast_uid, use_lot_cost_as_inventory_cost FROM inv_mast_lot WHERE inv_mast_uid IN (SELECT inv_mast_uid FROM @items);

  IF @commit = 1 BEGIN COMMIT; PRINT 'COMMITTED.'; END
  ELSE BEGIN ROLLBACK; PRINT 'DRY RUN - all checks passed, ROLLED BACK. Set @commit = 1 to apply.'; END
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK;
  PRINT 'FAILED - rolled back, nothing changed: ' + ERROR_MESSAGE();
  THROW;
END CATCH;
