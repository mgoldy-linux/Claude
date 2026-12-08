/* SA 61141 part 2 - READ-ONLY, run on PROD.
   Part 1 showed at loc 342 (the order line's ship loc):
     inv_loc      on hand 2440.199 SF, qty_allocated 0
     lot_bin_xref F19D 1855.926 (ALL allocated), F4B 34.369 free, G22C 549.904 free  => 584.273 SF free = 17 CT (the "17 available")
     lot 342/CBV  qty_on_hand 1855.926, qty_allocated 1855.926  => lot header says ZERO free, and is 584.273 short of the bins
   Hypothesis: the lot header is out of sync with lot_bin_xref, so the commit finds no available lot.
   Questions here: (A) prove the gap, (B) what is holding the F19D allocation (no oe_line at 342 holds it),
   (C) history of F4B / G22C / F19D. */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @uid int = 127844, @loc decimal(19,0) = 342;

/* A) lot header vs lot_bin_xref vs inv_loc, loc 342 - the three numbers should agree */
SELECT 'inv_loc' AS src, il.qty_on_hand, il.qty_allocated
FROM dbo.inv_loc il WHERE il.inv_mast_uid = @uid AND il.location_id = @loc
UNION ALL
SELECT 'lot header ' + l.lot, l.qty_on_hand, l.qty_allocated
FROM dbo.lot l WHERE l.inv_mast_uid = @uid AND l.location_id = @loc
UNION ALL
SELECT 'lot_bin_xref sum', SUM(x.qty_linked), SUM(x.qty_allocated)
FROM dbo.lot_bin_xref x WHERE x.inv_mast_uid = @uid AND x.location_id = @loc;

/* B1) what holds the F19D allocation? lot/bin doc lines (all doc types: PT, OR, RB, LA...). May include other items on lot 'CBV'. */
SELECT TOP (100) d.*
FROM dbo.document_line_lot_bin_xref d
WHERE d.lot_cd = 'CBV' AND d.bin_cd = 'F19D'
  AND (d.qty_to_change <> 0 OR d.qty_applied <> 0);

/* B2) open transfer lines for the item (an allocation for a transfer would not show on oe_line) */
SELECT TOP (30) tl.*
FROM dbo.transfer_line tl
WHERE tl.inv_mast_uid = @uid
ORDER BY tl.transfer_no DESC;

/* B3) recent pick tickets for the item */
SELECT TOP (30) pd.*
FROM dbo.oe_pick_ticket_detail pd
WHERE pd.inv_mast_uid = @uid
ORDER BY pd.pick_ticket_no DESC;

/* C) full audit history for the three bins at 342 (and G22B, the bin Teresa's session touched), newest first */
SELECT a.lot_bin_xref_audit_uid, a.sql_current_timestamp, a.last_maintained_by, a.action_type,
       a.bin_cd, a.qty_linked_before, a.qty_linked_after, a.qty_allocated_before, a.qty_allocated_after
FROM dbo.lot_bin_xref_audit a
WHERE a.inv_mast_uid = @uid AND a.location_id = @loc
ORDER BY a.lot_bin_xref_audit_uid DESC;
