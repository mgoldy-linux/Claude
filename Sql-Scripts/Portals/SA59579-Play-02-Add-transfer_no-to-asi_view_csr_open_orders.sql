-- SA 59579 - STEP 2 (Play only): add transfer_no to asi_view_csr_open_orders, and PROVE nothing else changed.
-- Run on P21Dev.allsurfaces.com / P21Play, in ONE SSMS session (temp tables survive the GOs). Run AFTER step 1.
-- Show the Messages tab too: it carries the logical reads / CPU for before and after.
USE P21Play;
GO
SET STATISTICS IO ON; SET STATISTICS TIME ON;
-- BEFORE snapshot (old view, 19 columns)
SELECT * INTO #old FROM dbo.asi_view_csr_open_orders;
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
GO
/*
    asi_view_csr_open_orders
    SA-48732 - CSR Open Order Team portal  (+ SA 59579: transfer_no column, DRAFT for Play)

    Purpose-built view for the CSR Open Order Team portal. Replaces kb_view_open_orders +
    kb_view_salesrep for this portal, retiring the last kb_ dependencies.

    WHY A VIEW (not inline DataWindow SQL):
    The portal .srd's retrieve= SQL is parsed by PowerBuilder to build the DataWindow object.
    Inlining the nested CASE / COALESCE / NULLIF expressions and the IN (SELECT ...) role filter
    made PB fail to build the element -- a null-reference crash in SelectElement, thrown BEFORE
    the query ever executes (so no SQL error is surfaced). The original portal worked precisely
    because its DataWindow SQL was a trivial list of column references over kb_view_open_orders.
    Keep the DataWindow SQL dumb; keep the logic here.

    Deploy to: P21Play (P21Dev.allsurfaces.com) -> P21 (P21.allsurfaces.com)
    Grants required: p21_application_role, PxxiUser   (see bottom)
*/
CREATE OR ALTER VIEW dbo.asi_view_csr_open_orders
AS
SELECT
    taker.name AS taker,
    CASE WHEN LEN(RTRIM(LTRIM(ISNULL(sr_ud.nickname, '')))) > 0
         THEN sr_ud.nickname ELSE sr.first_name END + ' ' + sr.last_name AS salesrep,
    oeh.location_id,
    cust.customer_id,
    cust.customer_name,
    oeh.order_no,
    oel.line_no,
    im.item_id,
    im.item_desc,
    (oel.unit_quantity * oel.unit_size) - oel.qty_invoiced - oel.qty_canceled AS qty_open,
    im.base_unit,
    CASE COALESCE(oelud.extended_reward, 0)
        WHEN 0 THEN (oel.qty_ordered - oel.qty_invoiced - oel.qty_canceled)
            * (oel.unit_price / oel.pricing_unit_size)
        ELSE
            CASE COALESCE(oel.qty_ordered, 0)
                WHEN 0 THEN ((oel.unit_quantity * oel.unit_size) - oel.qty_invoiced - oel.qty_canceled)
                    * (oel.unit_price / oel.pricing_unit_size)
                ELSE (((oel.unit_quantity * oel.unit_size) - oel.qty_invoiced - oel.qty_canceled)
                    * (oel.unit_price / oel.pricing_unit_size)) - oelud.extended_reward
            END
    END AS open_value,
    oeh.po_no AS customer_po_no,
    oeh.order_date,
    pt.print_date AS pick_ticket_print_date,
    oel.required_date,
    oel.disposition,
    oeh.validation_status,
    oeh.approved,
    -- SA 59579: LAST column in the SELECT (the DataWindow binds by position). Shown in the portal right after Disp.
    xfer.transfer_no

FROM oe_hdr AS oeh
INNER JOIN oe_line AS oel
    ON oel.order_no = oeh.order_no
-- primary_salesrep only: oe_hdr_salesrep carries split commissions (1.16M orders have 2 reps,
-- some have 5) and would otherwise multiply the order lines. Do NOT remove this predicate.
INNER JOIN oe_hdr_salesrep AS ohsr
    ON ohsr.order_number = oeh.order_no
   AND ohsr.primary_salesrep = 'Y'
LEFT JOIN customer AS cust
    ON cust.customer_id = oeh.customer_id
LEFT JOIN inv_mast AS im
    ON im.inv_mast_uid = oel.inv_mast_uid
LEFT JOIN oe_line_ud AS oelud
    ON oelud.order_no = oel.order_no
   AND oelud.line_no = oel.line_no
-- SA 59579: transfer # only for Disposition T lines. asi_view_oe_line_transfer is one row per order line,
-- so this LEFT JOIN cannot multiply rows.
LEFT JOIN dbo.asi_view_oe_line_transfer AS xfer
    ON xfer.order_no = oel.order_no
   AND xfer.line_no = oel.line_no
   AND oel.disposition = 'T'
LEFT JOIN users AS taker
    ON taker.id = oeh.taker
-- Salesrep is LINE-level by design: a line can be reassigned to a different rep than the order
-- header carries, and ~40% of open lines are. Fall back to the header rep only when the line has
-- no rep of its own, otherwise the column is blank even though Order Entry shows a rep.
-- NULLIF guards UD fields stored as 0 rather than NULL.
LEFT JOIN contacts AS sr
    ON sr.id = COALESCE(
            CONVERT(VARCHAR(16), NULLIF(oelud.updated_salesrep_id, 0)),
            CONVERT(VARCHAR(16), NULLIF(oelud.oe_salesrep_id, 0)),
            ohsr.salesrep_id)
LEFT JOIN contacts_ud AS sr_ud
    ON sr_ud.id = sr.id
LEFT JOIN (
        SELECT oept.order_no, oeptd.oe_line_no, MAX(oept.print_date) AS print_date
        FROM oe_pick_ticket AS oept
        LEFT JOIN oe_pick_ticket_detail AS oeptd
            ON oeptd.pick_ticket_no = oept.pick_ticket_no
        WHERE oept.delete_flag = 'N'
          AND oept.printed_flag = 'Y'
        GROUP BY oept.order_no, oeptd.oe_line_no
    ) AS pt
    ON pt.order_no = oeh.order_no
   AND pt.oe_line_no = oel.line_no

WHERE oeh.completed <> 'Y'
  AND oeh.projected_order <> 'Y'
  AND oeh.rma_flag <> 'Y'
  AND oel.complete <> 'Y'
  AND oel.delete_flag <> 'Y'
  AND oel.cancel_flag <> 'Y'
  AND oel.parent_oe_line_uid = 0
  -- Taker is on the CSR team. Roster resolves at query time, so role changes need no portal edit.
  -- Integration accounts are excluded so web/EDI volume does not swamp the team's real work.
  AND oeh.taker IN (
        SELECT u.id
        FROM users AS u
        INNER JOIN roles AS r
            ON r.role_uid = u.role_uid
        WHERE r.role IN ('Customer Service', 'Customer Service Manager')
          AND u.delete_flag = 'N'
          AND u.id NOT IN ('ECOMM', 'ESTORE', 'SHAGTOOLS')
    );
GO

-- CREATE OR ALTER preserves existing grants, so these are only needed on first deploy
-- to a given environment. Safe (no-op) to re-run on later deploys.
GRANT SELECT ON dbo.asi_view_csr_open_orders TO p21_application_role;
GRANT SELECT ON dbo.asi_view_csr_open_orders TO PxxiUser;
GO
GO
SET STATISTICS IO ON; SET STATISTICS TIME ON;
-- AFTER snapshot (new view, 20 columns)
SELECT * INTO #new FROM dbo.asi_view_csr_open_orders;
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
GO
-- 1. Same rows? both must return 0 rows (new view minus transfer_no vs the old snapshot)
SELECT 'in OLD not NEW' AS dir, COUNT(*) AS n FROM (SELECT * FROM #old EXCEPT SELECT taker,salesrep,location_id,customer_id,customer_name,order_no,line_no,item_id,item_desc,qty_open,base_unit,open_value,customer_po_no,order_date,pick_ticket_print_date,required_date,disposition,validation_status,approved FROM #new) a
UNION ALL
SELECT 'in NEW not OLD', COUNT(*) FROM (SELECT taker,salesrep,location_id,customer_id,customer_name,order_no,line_no,item_id,item_desc,qty_open,base_unit,open_value,customer_po_no,order_date,pick_ticket_print_date,required_date,disposition,validation_status,approved FROM #new EXCEPT SELECT * FROM #old) b;
-- 2. Row counts: must be identical
SELECT (SELECT COUNT(*) FROM #old) AS old_rows, (SELECT COUNT(*) FROM #new) AS new_rows;
-- 3. transfer_no only ever on Disp T lines; how many T lines have one
SELECT disposition, COUNT(*) AS lines_n, SUM(CASE WHEN transfer_no IS NOT NULL THEN 1 ELSE 0 END) AS with_transfer_no
FROM #new GROUP BY disposition ORDER BY lines_n DESC;
-- 4. 10 Disp T lines WITH a number to click-test in the portal
SELECT TOP (10) order_no, line_no, customer_id, transfer_no FROM #new WHERE transfer_no IS NOT NULL ORDER BY order_no DESC;
DROP TABLE #old, #new;
-- ROLLBACK (if needed): re-run Portals\SA-48732\asi_view_csr_open_orders.sql on Play (CREATE OR ALTER restores the 19-column view).


