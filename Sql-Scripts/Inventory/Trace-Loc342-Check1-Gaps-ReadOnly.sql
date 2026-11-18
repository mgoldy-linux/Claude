/*
  Loc 342 - trace the on-hand vs bin-sum gaps found by Check-Loc342-Inventory-Integrity-ReadOnly.sql (11/18 run).  READ-ONLY.
  Items: JOHFM18205 (-764.80), JOHBVS19409 (-339), CON72005121 (-317.997), FOPDR 3/8X6.75X6 SADDLEBRONC (-108),
         MDPCM1750HSI12 (+42), MDPCM1750HTI12 (-42).  Bins hold MORE than on-hand except MDPCM1750HSI12.
  Run on Prod.  Look for the date the gap opened: a transaction that moved on-hand but not the bins (or the reverse).
*/
USE P21;
SET NOCOUNT ON;
DECLARE @loc decimal(19,0) = 342;
DECLARE @since datetime = '2026-09-01';

DECLARE @items TABLE (inv_mast_uid int PRIMARY KEY, item_id varchar(40));
INSERT @items SELECT inv_mast_uid, item_id FROM inv_mast
WHERE item_id IN ('JOHFM18205','JOHBVS19409','CON72005121','FOPDR 3/8X6.75X6 SADDLEBRONC','MDPCM1750HSI12','MDPCM1750HTI12');

-- 1. Transactions (what moved on-hand)
SELECT i.item_id, t.transaction_number, t.trans_type, t.document_no, t.quantity, t.on_hand_before_trans, t.date_created, t.last_maintained_by
FROM inv_tran t JOIN @items i ON i.inv_mast_uid = t.inv_mast_uid
WHERE t.location_id = @loc AND t.date_created >= @since
ORDER BY i.item_id, t.date_created;

-- 2. Bin changes (what moved the bins)
SELECT i.item_id, a.bin, a.action_type, a.quantity_delta, a.qty_allocated_delta, a.sql_current_user, a.sql_current_timestamp
FROM inv_bin_audit a JOIN @items i ON i.inv_mast_uid = a.inv_mast_uid
WHERE a.location_id = @loc AND a.sql_current_timestamp >= @since
  AND (a.quantity_delta <> 0 OR a.action_type = 'INSERT')
ORDER BY i.item_id, a.inv_bin_audit_uid;

-- 3. Lot-link changes
SELECT i.item_id, a.bin_cd, '['+a.lot_cd+']' AS lot_cd, a.action_type, a.qty_linked_before, a.qty_linked_after, a.sql_current_user, a.sql_current_timestamp
FROM lot_bin_xref_audit a JOIN @items i ON i.inv_mast_uid = a.inv_mast_uid
WHERE a.location_id = @loc AND a.sql_current_timestamp >= @since AND a.qty_linked_before <> a.qty_linked_after
ORDER BY i.item_id, a.lot_bin_xref_audit_uid;
