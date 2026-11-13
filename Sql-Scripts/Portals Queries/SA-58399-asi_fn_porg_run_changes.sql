/* SA 58399 - PORG saved-run change portal
   dbo.asi_fn_porg_run_changes(@supplier_list)
   Shows the lines of the NEWEST saved PORG run for one criteria, marked against the run before it:
     NEW     = line is in the newest run, not in the previous one
     GONE    = line was in the previous run, not in the newest (e.g. order cancelled)
     CHANGED = same line, different recommended qty
     SAME    = unchanged
   A criteria is identified by its supplier list text (gpor_run_hdr.supplier_id_list, e.g. criteria 466 in Training
   = '3002733, 3012610, 3013202, 3013980'). Same list in two locations would be merged - add a location filter then.
   "Valid run" = has detail lines, or is a real empty run (detail_count = 0). Runs whose lines were purged
   (Training deletes lines of closed manual runs) are skipped so they do not look like "everything is gone".
   Inline TVF, read-only, no kb_/js_/ds_ objects. Prod keeps lines for months (DW check 11/13: ~700 runs/month).
   Deploy order: function first, then the .srd (porg_run_changes.srd) and the portal element. */

CREATE OR ALTER FUNCTION dbo.asi_fn_porg_run_changes (@supplier_list varchar(500))
RETURNS TABLE
AS
RETURN
WITH valid AS (
    SELECT h.gpor_run_hdr_uid, h.date_created
    FROM dbo.gpor_run_hdr h
    WHERE CONVERT(varchar(500), h.supplier_id_list) = @supplier_list
      AND (h.detail_count = 0
           OR EXISTS (SELECT 1 FROM dbo.gpor_run r WHERE r.gpor_run_hdr_uid = h.gpor_run_hdr_uid))
),
cur AS (
    SELECT TOP (1) gpor_run_hdr_uid, date_created FROM valid ORDER BY gpor_run_hdr_uid DESC
),
prv AS (
    SELECT TOP (1) v.gpor_run_hdr_uid, v.date_created
    FROM valid v
    CROSS JOIN cur
    WHERE v.gpor_run_hdr_uid < cur.gpor_run_hdr_uid
    ORDER BY v.gpor_run_hdr_uid DESC
),
c AS (
    SELECT r.order_no, r.order_line_no, r.item_id, r.item_desc, r.supplier_id, r.customer_name,
           r.recommended_qty_to_order AS qty, r.required_date
    FROM dbo.gpor_run r JOIN cur ON cur.gpor_run_hdr_uid = r.gpor_run_hdr_uid
),
p AS (
    SELECT r.order_no, r.order_line_no, r.item_id, r.item_desc, r.supplier_id, r.customer_name,
           r.recommended_qty_to_order AS qty, r.required_date
    FROM dbo.gpor_run r JOIN prv ON prv.gpor_run_hdr_uid = r.gpor_run_hdr_uid
)
SELECT
    change_status = CAST(CASE WHEN p.item_id IS NULL THEN 'NEW'
                              WHEN c.item_id IS NULL THEN 'GONE'
                              WHEN p.qty <> c.qty    THEN 'CHANGED'
                              ELSE 'SAME' END AS varchar(7)),
    order_no      = CAST(COALESCE(c.order_no, p.order_no) AS varchar(8)),
    line_no       = COALESCE(c.order_line_no, p.order_line_no),
    customer_name = CAST(COALESCE(c.customer_name, p.customer_name) AS varchar(60)),
    item_id       = CAST(COALESCE(c.item_id, p.item_id) AS varchar(40)),
    item_desc     = CAST(COALESCE(c.item_desc, p.item_desc) AS varchar(40)),
    supplier_name = CAST(s.supplier_name AS varchar(40)),
    qty_to_order  = CAST(c.qty AS decimal(19,2)),
    prev_qty      = CAST(p.qty AS decimal(19,2)),
    required_date = CONVERT(varchar(10), COALESCE(c.required_date, p.required_date), 101),
    run_time      = CONVERT(varchar(16), (SELECT date_created FROM cur), 120),
    prev_run_time = CONVERT(varchar(16), (SELECT date_created FROM prv), 120)
FROM c
FULL JOIN p
  ON  p.item_id = c.item_id
  AND ISNULL(p.order_no, '')      = ISNULL(c.order_no, '')
  AND ISNULL(p.order_line_no, 0)  = ISNULL(c.order_line_no, 0)
  AND ISNULL(p.supplier_id, 0)    = ISNULL(c.supplier_id, 0)
LEFT JOIN dbo.supplier s
  ON s.supplier_id = COALESCE(c.supplier_id, p.supplier_id);
GO

-- New objects do not inherit P21 grants. Same two grantees as the SA 57068 functions. Safe to re-run.
GRANT SELECT ON dbo.asi_fn_porg_run_changes TO p21_application_role
GRANT SELECT ON dbo.asi_fn_porg_run_changes TO PxxiUser
GO

-- VERIFY (Training, criteria 466):
-- SELECT * FROM dbo.asi_fn_porg_run_changes('3002733, 3012610, 3013202, 3013980')
-- ORDER BY CASE change_status WHEN 'NEW' THEN 1 WHEN 'CHANGED' THEN 2 WHEN 'GONE' THEN 3 ELSE 4 END, order_no, item_id;
-- ROLLBACK: DROP FUNCTION dbo.asi_fn_porg_run_changes;
