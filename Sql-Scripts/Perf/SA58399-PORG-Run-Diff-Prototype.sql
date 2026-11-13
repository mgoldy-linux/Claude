/* SA 58399 - PORG saved-session change detection (PROTOTYPE, read-only)
   Compares the newest gpor_run_hdr to the one before it for the same criteria
   (same supplier_id_list + purchasing_location_id) and lists lines that are
   NEW / GONE / CHANGED. Basis for an alert or a "new PO requests" portal.
   Tested on Training (P21Training) 11/13 against runs 801978/801980/801981.
   Caveats: P21 auto-deletes old runs (AutoDeleteGPORRun) - check retention in Prod;
   Open Latest Saved Session reads FILES, this reads the run tables (same data, not same screen).
   No kb_/js_/ds_ objects used. */

DECLARE @supplier_list varchar(500) = '3002733, 3012610, 3013202, 3013980';  -- criteria 466 in Training; set per criteria
DECLARE @loc decimal(19,0) = NULL;   -- optional purchasing_location_id filter

;WITH runs AS (
    SELECT gpor_run_hdr_uid,
           rn = ROW_NUMBER() OVER (ORDER BY gpor_run_hdr_uid DESC)
    FROM dbo.gpor_run_hdr
    WHERE CONVERT(varchar(500), supplier_id_list) = @supplier_list   -- column is type text
      AND (@loc IS NULL OR purchasing_location_id = @loc)
      AND detail_count > 0               -- skip runs that found nothing / were purged
),
cur  AS (SELECT r.item_id, r.order_no, r.customer_id, r.supplier_id, r.recommended_qty_to_order qty
         FROM dbo.gpor_run r JOIN runs n ON n.gpor_run_hdr_uid = r.gpor_run_hdr_uid AND n.rn = 1),
prev AS (SELECT r.item_id, r.order_no, r.customer_id, r.supplier_id, r.recommended_qty_to_order qty
         FROM dbo.gpor_run r JOIN runs n ON n.gpor_run_hdr_uid = r.gpor_run_hdr_uid AND n.rn = 2)
SELECT change = CASE WHEN p.item_id IS NULL THEN 'NEW'
                     WHEN c.item_id IS NULL THEN 'GONE' ELSE 'CHANGED' END,
       item_id   = COALESCE(c.item_id,  p.item_id),
       order_no  = COALESCE(c.order_no, p.order_no),
       customer_id = COALESCE(c.customer_id, p.customer_id),
       prev_qty  = p.qty,
       new_qty   = c.qty
FROM cur c
FULL JOIN prev p
  ON p.item_id = c.item_id AND ISNULL(p.order_no,0) = ISNULL(c.order_no,0)
 AND ISNULL(p.supplier_id,0) = ISNULL(c.supplier_id,0)
WHERE p.item_id IS NULL OR c.item_id IS NULL OR p.qty <> c.qty
ORDER BY change, order_no, item_id;
