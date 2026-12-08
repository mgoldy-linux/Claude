/* SA 61141 - Teresa Doerr (TSF): item CBVEWH5773 shows 17 CT available but can't commit 2 CT on
   order 6307851 (New Cooperative, loc 341). Message: "There are no lots assigned to fulfill the
   allocated quantity, or previously assigned lots are no longer available. Proceed to de-allocate?"

   READ-ONLY. Run on PROD (P21.allsurfaces.com) - the order is same-day (12/7-12/8), so the DW is too stale.
   Run each section separately and paste back the results (or screenshots).

   What each section answers:
     1) item flags   - is it lot-tracked / bin-tracked at all?
     2) inv_loc      - item-level qty at 341 (this is the "17 available" Teresa sees)
     3) lot_bin_xref - lot/bin-level stock at 341 (this is what the commit actually needs)
     4) lot          - the lot rows behind those (expired / inactive / zero?)
     5) order line   - what the order line holds (qty_allocated set with or without lots)
     6) doc-line lot - lot rows attached to the order line (Lot tab) - OR type
     7) other demand - other open orders holding allocation on this item at 341
*/
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @item   varchar(40) = 'CBVEWH5773',
        @loc    decimal(19,0) = 341,       -- Walcro Sioux Falls (sales loc on the order); change if stock sits at another loc
        @order  varchar(10) = '6307851';

DECLARE @uid int = (SELECT inv_mast_uid FROM dbo.inv_mast WHERE item_id = @item);
SELECT @uid AS inv_mast_uid;

/* 1) item flags */
SELECT im.inv_mast_uid, im.item_id, im.track_lots, im.delete_flag, im.default_selling_unit, im.default_purchasing_unit
FROM dbo.inv_mast im
WHERE im.inv_mast_uid = @uid;

/* 2) item/location-level quantities (SELECT * - column names vary by version) */
SELECT il.*
FROM dbo.inv_loc il
WHERE il.inv_mast_uid = @uid
ORDER BY il.location_id;

/* 3) lot/bin-level stock - ALL locations, so a wrong-location lot shows up */
SELECT lbx.location_id, lbx.lot_cd, lbx.bin_cd, lbx.qty_linked, lbx.qty_allocated,
       lbx.qty_linked - lbx.qty_allocated AS qty_free_in_bin
FROM dbo.lot_bin_xref lbx
WHERE lbx.inv_mast_uid = @uid
  AND (lbx.qty_linked <> 0 OR lbx.qty_allocated <> 0)
ORDER BY lbx.location_id, lbx.lot_cd, lbx.bin_cd;

/* 3b) totals per location: compare to section 2 - a gap = stock with no lot/bin */
SELECT lbx.location_id,
       SUM(lbx.qty_linked)    AS lot_bin_qty_linked,
       SUM(lbx.qty_allocated) AS lot_bin_qty_allocated
FROM dbo.lot_bin_xref lbx
WHERE lbx.inv_mast_uid = @uid
GROUP BY lbx.location_id;

/* 4) lot header rows (expiry / status columns, if any) */
SELECT l.*
FROM dbo.lot l
WHERE l.inv_mast_uid = @uid;

/* 5) the order line */
SELECT oh.order_no, oh.location_id AS hdr_location, ol.line_no, ol.inv_mast_uid, ol.ship_loc_id,
       ol.qty_ordered, ol.qty_allocated, ol.qty_canceled, ol.complete, ol.cancel_flag, ol.unit_of_measure
FROM dbo.oe_hdr oh
JOIN dbo.oe_line ol ON ol.order_no = oh.order_no
WHERE oh.order_no = @order
  AND ol.inv_mast_uid = @uid;

/* 6) lot rows attached to the order line (Lot tab). oe_line_lot is empty - use document_line_lot */
SELECT dll.*
FROM dbo.document_line_lot dll
WHERE dll.document_type = 'OR'
  AND dll.document_no   = @order;

/* 6b) lot/bin audit - who touched allocation on this item in the last 3 days */
SELECT TOP (100) a.*
FROM dbo.lot_bin_xref_audit a
WHERE a.inv_mast_uid = @uid
  AND a.sql_current_timestamp >= DATEADD(DAY, -3, GETDATE())
ORDER BY a.sql_current_timestamp DESC;

/* 7) every other open order line holding allocation on this item */
SELECT ol.order_no, ol.line_no, ol.ship_loc_id, ol.qty_ordered, ol.qty_allocated, oh.order_date, oh.completed
FROM dbo.oe_line ol
JOIN dbo.oe_hdr oh ON oh.order_no = ol.order_no
WHERE ol.inv_mast_uid = @uid
  AND ol.qty_allocated <> 0
  AND ISNULL(ol.complete, 'N') = 'N'
  AND ISNULL(ol.cancel_flag, 'N') = 'N'
ORDER BY ol.ship_loc_id, oh.order_date;
