/*
  SA 59384 - Johnson (JOH*) receipts: what happened to the bin quantities?  READ-ONLY.
  Run on the DW (asdwdb01.ahi.local / P21) - data is last night's restore (~2:05 AM), so it already
  includes Mark's 11/16 rebuild. Use Prod only for same-day data. No kb_/js_/ds_ objects used.
  Nothing here was measured for logical reads (small, key-seek queries); not run on Prod.

  Three receipts (location 342 = TSF):
    JOHFM18209        PO 4330222  receipt 5824654  11/10  bins H15A, H18A, H21E  (inv_mast_uid 125796)
    JOHPHS17806       PO 4328229  receipt 5817794  10/27  bins H13C, H14C         (inv_mast_uid 125804)
    JOHVTWPCASP23801  PO 4325842  receipt 5811811  10/14  bins H22C, H5E, H9A     (inv_mast_uid 154459)

  FINDINGS (DW, 11/17 morning):
    1. 11/10 3:14:16 PM  Teresa's receipt posted correctly: inv_tran RECPT +2294.40, inv_bin and
       lot_bin_xref (lot VIETNAM) = 764.80 in each of H15A, H18A, H21E.
    2. 11/11 3:42:01 AM  nightly job (AHI\sqlsvc, last_maintained_by 'dbo') set lot_bin_xref.qty_linked
       for H15A and H18A from 764.80 to 0 while inv_bin still held 764.80  = the "shows in one place
       but not the other" symptom. H21E was not touched. WHY is NOT established.
       SAME PATTERN on JOHVTWPCASP23801: received 10/14 into H11A/H5E/H9A/H22C, and the nightly job (sqlsvc) zeroed the
       lot link for H9A/H5E/H22C on 10/15 3:56 AM. So it looks like the nightly job, not Teresa's receiving
       (candidate: nightly p21_rebuild_inventory_master step - unproven).
    3. 11/16 3:06:34 PM  ahi\MGOLDYN's rebuild set inv_bin H15A and H18A to 0 (-764.80 each) to match
       the zeroed lot link. inv_loc.qty_on_hand and inv_tran were left alone, so on-hand 3078.32 vs
       bin sum 1548.72 - a 1529.60 gap (= 2 x 764.80). The stock is now in the on-hand total but in no bin.
    4. The other two items (JOHPHS17806, JOHVTWPCASP23801): on-hand = bin sum, no 11/16 bin changes.
*/
USE P21;
SET NOCOUNT ON;

DECLARE @loc decimal(19,0) = 342;
DECLARE @items TABLE (inv_mast_uid int PRIMARY KEY);
INSERT @items VALUES (125796),(125804),(154459);

-- 1. The receipts behind the three POs
SELECT h.po_number, h.receipt_number, h.date_created, h.created_by, h.delete_flag,
       im.item_id, l.qty_received, l.unit_of_measure, l.retrieved_by_wms
FROM inventory_receipts_hdr h
JOIN inventory_receipts_line l ON l.receipt_number = h.receipt_number
JOIN inv_mast im ON im.inv_mast_uid = l.inv_mast_uid
WHERE h.po_number IN (4330222, 4328229, 4325842);

-- 2. On-hand vs bin sum vs lot-bin link, per item (a gap = stock that is not in any bin)
SELECT im.item_id, l.qty_on_hand,
       bins.bin_sum, l.qty_on_hand - ISNULL(bins.bin_sum,0) AS on_hand_minus_bins,
       lbx.linked_sum, ISNULL(bins.bin_sum,0) - ISNULL(lbx.linked_sum,0) AS bins_minus_lot_link
FROM inv_loc l
JOIN @items i ON i.inv_mast_uid = l.inv_mast_uid
JOIN inv_mast im ON im.inv_mast_uid = l.inv_mast_uid
OUTER APPLY (SELECT SUM(quantity)   bin_sum    FROM inv_bin       b WHERE b.inv_mast_uid=l.inv_mast_uid AND b.location_id=l.location_id) bins
OUTER APPLY (SELECT SUM(qty_linked) linked_sum FROM lot_bin_xref  x WHERE x.inv_mast_uid=l.inv_mast_uid AND x.location_id=l.location_id) lbx
WHERE l.location_id = @loc;

-- 3. Bin-level timeline: who changed inv_bin and when (the proof)
SELECT im.item_id, a.bin, a.action_type, a.quantity_before, a.quantity_after, a.quantity_delta,
       a.sql_current_user, a.sql_current_timestamp
FROM inv_bin_audit a
JOIN @items i ON i.inv_mast_uid = a.inv_mast_uid
JOIN inv_mast im ON im.inv_mast_uid = a.inv_mast_uid
WHERE a.location_id = @loc AND a.sql_current_timestamp >= '2026-10-14'
  AND (a.quantity_delta <> 0 OR a.qty_allocated_delta <> 0 OR a.action_type = 'INSERT')
ORDER BY a.inv_bin_audit_uid;

-- 4. Same for the lot-to-bin link (shows the 11/11 3:42 AM nightly change)
SELECT im.item_id, a.bin_cd, a.lot_cd, a.action_type, a.qty_linked_before, a.qty_linked_after,
       a.sql_current_user, a.last_maintained_by, a.sql_current_timestamp
FROM lot_bin_xref_audit a
JOIN @items i ON i.inv_mast_uid = a.inv_mast_uid
JOIN inv_mast im ON im.inv_mast_uid = a.inv_mast_uid
WHERE a.location_id = @loc AND a.sql_current_timestamp >= '2026-10-14'
  AND a.qty_linked_before <> a.qty_linked_after
ORDER BY a.lot_bin_xref_audit_uid;

-- 5. Receipt transaction and its bin detail (what the receipt itself wrote)
SELECT im.item_id, t.transaction_number, t.trans_type, t.document_no, t.quantity, t.on_hand_before_trans, t.date_created, t.last_maintained_by,
       d.bin, d.quantity AS bin_qty
FROM inv_tran t
JOIN inv_mast im ON im.inv_mast_uid = t.inv_mast_uid
LEFT JOIN inv_tran_bin_detail d ON d.transaction_number = t.document_no
                               AND d.inv_mast_uid = t.inv_mast_uid AND d.location_id = t.location_id
WHERE t.location_id = @loc AND t.trans_type = 'RECPT'
  AND t.document_no IN (5824654, 5817794, 5811811);

-- 6. Optional: other Johnson items at 342 with the same on-hand vs bin gap (find more of the same)
SELECT im.item_id, l.qty_on_hand, bins.bin_sum, l.qty_on_hand - bins.bin_sum AS gap
FROM inv_loc l
JOIN inv_mast im ON im.inv_mast_uid = l.inv_mast_uid
CROSS APPLY (SELECT ISNULL(SUM(quantity),0) bin_sum FROM inv_bin b WHERE b.inv_mast_uid=l.inv_mast_uid AND b.location_id=l.location_id) bins
WHERE l.location_id = @loc AND im.item_id LIKE 'JOH%' AND l.track_bins = 'Y'
  AND ABS(l.qty_on_hand - bins.bin_sum) > 0.005
ORDER BY ABS(l.qty_on_hand - bins.bin_sum) DESC;
