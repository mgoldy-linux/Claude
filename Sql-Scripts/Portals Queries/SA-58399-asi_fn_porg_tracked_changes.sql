/* SA 58399 - PORG tracked criteria: what changed between the last two scheduled runs
   dbo.asi_fn_porg_tracked_changes()   (no parameters; v2 of asi_fn_porg_run_changes, which stays in place)

   TRACKED CRITERIA = every ACTIVE, NOT-DELETED scheduled job whose window is PO Requirements Generation
   (m_generatepurchaseorder). The criteria id is read from the job's own settings (po_criteria_id in job_config).
   RUN <-> JOB LINK: scheduled_job_history has a Started and a Success row per run. A gpor_run_hdr belongs to the job
   when its date_created falls between that run's Started and Success times (1 s slack). Manual/ad hoc Generates have
   no job, so they drop out. Prod history keeps ~30 days (DW check 11/13), enough for "latest two runs".
   For each criteria: newest valid run vs the one before it ->
     NEW / GONE / CHANGED / SAME, or FIRST when there is no earlier run to compare to.
   "Valid run" = has detail lines, or is a real empty run (detail_count = 0); purged runs are skipped.
   Last column run_no = gpor_run_hdr_uid of the newest run (added 11/16): purchasers pick the file with that number in PORG > Restore Requirements.
   Inline TVF, read-only, no kb_/js_/ds_ objects. Look-back window below is 35 days.
   No xml methods (error 1934 under P21's SET options) - criteria id parsed with CHARINDEX/SUBSTRING.
   Deploy order: function first, then porg_tracked_changes.srd, then the portal element.
   KNOWN LIMITS: two active jobs for the SAME criteria are merged (treated as one criteria). Same-second jobs are told apart by
   the criteria's own supplier list / location (11/16); two GROUP-based criteria (no list, no location) in the same second
   could still mis-link (rare). */

CREATE OR ALTER FUNCTION dbo.asi_fn_porg_tracked_changes ()
RETURNS TABLE
AS
RETURN
WITH jobs AS (
    -- criteria id is read with plain string functions, NOT the xml .value() method: P21's connection runs with
    -- ANSI_NULLS/ANSI_WARNINGS/ANSI_PADDING/CONCAT_NULL_YIELDS_NULL off and xml methods then fail (error 1934).
    SELECT j.scheduled_job_uid,
           po_criteria_id = TRY_CONVERT(decimal(19,0),
               CASE WHEN k.p > 0
                    THEN SUBSTRING(k.cfg, k.p + k.l, CHARINDEX('"', k.cfg, k.p + k.l) - (k.p + k.l)) END)
    FROM dbo.scheduled_job j
    CROSS APPLY (SELECT cfg = CONVERT(nvarchar(max), j.job_config)) x
    CROSS APPLY (SELECT cfg = x.cfg,
                        p   = CHARINDEX('Name="po_criteria_id" Value="', x.cfg),
                        l   = LEN('Name="po_criteria_id" Value="')) k
    WHERE j.delete_flag = 'N'
      AND j.active_flag = 'Y'
      AND x.cfg LIKE '%<WindowName>m_generatepurchaseorder</WindowName>%'
),
win AS (   -- one row per completed scheduled run: when it started, when it finished
    SELECT jb.po_criteria_id, s.scheduled_job_uid,
           ended   = s.job_run_at_date,
           started = (SELECT MAX(st.job_run_at_date)
                      FROM dbo.scheduled_job_history st
                      WHERE st.scheduled_job_uid = s.scheduled_job_uid
                        AND st.job_run_status = 'Started'
                        AND st.job_run_at_date <= s.job_run_at_date)
    FROM dbo.scheduled_job_history s
    JOIN jobs jb ON jb.scheduled_job_uid = s.scheduled_job_uid
    WHERE s.job_run_status = 'Success'
      AND s.job_run_at_date >= DATEADD(day, -35, GETDATE())
      AND jb.po_criteria_id IS NOT NULL
),
runs AS (  -- header of each run, tagged with its criteria; keep valid runs only
    SELECT w.po_criteria_id, h.gpor_run_hdr_uid, h.date_created,
           rn = ROW_NUMBER() OVER (PARTITION BY w.po_criteria_id ORDER BY h.gpor_run_hdr_uid DESC)
    FROM win w
    JOIN dbo.gpor_run_hdr h
      ON h.date_created >= DATEADD(second, -1, w.started)
     AND h.date_created <= DATEADD(second,  1, w.ended)
    JOIN dbo.purchase_criteria pc ON pc.po_criteria_id = w.po_criteria_id
    WHERE h.date_created >= DATEADD(day, -35, GETDATE())
      -- tie-break when two jobs run in the same second (their windows overlap): a run must match its own
      -- criteria's explicit supplier list / location. Group-based criteria (list and location empty) pass.
      AND (NULLIF(REPLACE(CONVERT(varchar(500), pc.supplier_id_list), ' ', ''), '') IS NULL
           OR REPLACE(CONVERT(varchar(500), h.supplier_id_list), ' ', '') = REPLACE(CONVERT(varchar(500), pc.supplier_id_list), ' ', ''))
      AND (pc.location_id IS NULL OR h.purchasing_location_id = pc.location_id)
      AND (h.detail_count = 0
           OR EXISTS (SELECT 1 FROM dbo.gpor_run r WHERE r.gpor_run_hdr_uid = h.gpor_run_hdr_uid))
),
c AS (
    SELECT n.po_criteria_id, r.order_no, r.order_line_no, r.item_id, r.item_desc, r.supplier_id, r.customer_name,
           r.recommended_qty_to_order AS qty, r.required_date, n.date_created
    FROM runs n JOIN dbo.gpor_run r ON r.gpor_run_hdr_uid = n.gpor_run_hdr_uid
    WHERE n.rn = 1
),
p AS (
    SELECT n.po_criteria_id, r.order_no, r.order_line_no, r.item_id, r.item_desc, r.supplier_id, r.customer_name,
           r.recommended_qty_to_order AS qty, r.required_date, n.date_created
    FROM runs n JOIN dbo.gpor_run r ON r.gpor_run_hdr_uid = n.gpor_run_hdr_uid
    WHERE n.rn = 2
),
rt AS (    -- run times per criteria, also for criteria with an empty run
    SELECT po_criteria_id,
           cur_time  = MAX(CASE WHEN rn = 1 THEN date_created END),
           prev_time = MAX(CASE WHEN rn = 2 THEN date_created END),
           cur_run   = MAX(CASE WHEN rn = 1 THEN gpor_run_hdr_uid END)
    FROM runs WHERE rn <= 2 GROUP BY po_criteria_id
)
SELECT
    po_criteria_id = COALESCE(c.po_criteria_id, p.po_criteria_id),
    criteria_desc  = CAST(pc.description AS varchar(40)),
    change_status  = CAST(CASE WHEN rt.prev_time IS NULL THEN 'FIRST'
                               WHEN p.item_id IS NULL THEN 'NEW'
                               WHEN c.item_id IS NULL THEN 'GONE'
                               WHEN p.qty <> c.qty    THEN 'CHANGED'
                               ELSE 'SAME' END AS varchar(7)),
    order_no       = CAST(COALESCE(c.order_no, p.order_no) AS varchar(8)),
    line_no        = COALESCE(c.order_line_no, p.order_line_no),
    customer_name  = CAST(COALESCE(c.customer_name, p.customer_name) AS varchar(60)),
    item_id        = CAST(COALESCE(c.item_id, p.item_id) AS varchar(40)),
    item_desc      = CAST(COALESCE(c.item_desc, p.item_desc) AS varchar(40)),
    supplier_name  = CAST(s.supplier_name AS varchar(40)),
    qty_to_order   = CAST(c.qty AS decimal(19,2)),
    prev_qty       = CAST(p.qty AS decimal(19,2)),
    required_date  = CONVERT(varchar(10), COALESCE(c.required_date, p.required_date), 101),
    run_time       = CONVERT(varchar(16), rt.cur_time, 120),
    prev_run_time  = CONVERT(varchar(16), rt.prev_time, 120),
    run_no         = CAST(CAST(rt.cur_run AS decimal(19,0)) AS varchar(12))   -- = the number after gpor_ in the saved-session file name
FROM c
FULL JOIN p
  ON  p.po_criteria_id = c.po_criteria_id
  AND p.item_id = c.item_id
  AND ISNULL(p.order_no, '')     = ISNULL(c.order_no, '')
  AND ISNULL(p.order_line_no, 0) = ISNULL(c.order_line_no, 0)
  AND ISNULL(p.supplier_id, 0)   = ISNULL(c.supplier_id, 0)
JOIN rt ON rt.po_criteria_id = COALESCE(c.po_criteria_id, p.po_criteria_id)
LEFT JOIN dbo.purchase_criteria pc ON pc.po_criteria_id = COALESCE(c.po_criteria_id, p.po_criteria_id)
LEFT JOIN dbo.supplier s ON s.supplier_id = COALESCE(c.supplier_id, p.supplier_id);
GO

-- New objects do not inherit P21 grants. Same two grantees as the SA 57068 functions. Safe to re-run.
GRANT SELECT ON dbo.asi_fn_porg_tracked_changes TO p21_application_role
GRANT SELECT ON dbo.asi_fn_porg_tracked_changes TO PxxiUser
GO

-- VERIFY (Training):
-- SELECT * FROM dbo.asi_fn_porg_tracked_changes()
-- ORDER BY po_criteria_id, CASE change_status WHEN 'NEW' THEN 1 WHEN 'CHANGED' THEN 2 WHEN 'GONE' THEN 3 WHEN 'FIRST' THEN 4 ELSE 5 END, order_no, item_id;
-- ROLLBACK: DROP FUNCTION dbo.asi_fn_porg_tracked_changes;
