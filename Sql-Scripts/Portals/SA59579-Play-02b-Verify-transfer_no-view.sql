-- SA 59579 - STEP 2b (Play, READ-ONLY): prove the new asi_view_csr_open_orders (with transfer_no) returns the SAME rows as the
-- ORIGINAL view. The original query (from Portals\SA-48732\asi_view_csr_open_orders.sql) is run inline as the baseline,
-- so no "before" snapshot is needed and it is safe to re-run. Writes only to tempdb temp tables.
-- Run on P21Dev.allsurfaces.com / P21Play in a NEW query window; include the Messages tab (reads/CPU).
USE P21Play;
GO
IF OBJECT_ID('tempdb..#base') IS NOT NULL DROP TABLE #base;
IF OBJECT_ID('tempdb..#new')  IS NOT NULL DROP TABLE #new;
GO
SET STATISTICS IO ON; SET STATISTICS TIME ON;
-- ORIGINAL query, inline (19 columns)
SELECT * INTO #base FROM (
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
    oeh.approved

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
    )
) AS b;
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
GO
SET STATISTICS IO ON; SET STATISTICS TIME ON;
-- NEW view (20 columns)
SELECT * INTO #new FROM dbo.asi_view_csr_open_orders;
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;
GO
-- 1. same rows? both must be 0
SELECT 'in ORIGINAL not NEW' AS dir, COUNT(*) AS n FROM (SELECT taker,salesrep,location_id,customer_id,customer_name,order_no,line_no,item_id,item_desc,qty_open,base_unit,open_value,customer_po_no,order_date,pick_ticket_print_date,required_date,disposition,validation_status,approved FROM #base EXCEPT SELECT taker,salesrep,location_id,customer_id,customer_name,order_no,line_no,item_id,item_desc,qty_open,base_unit,open_value,customer_po_no,order_date,pick_ticket_print_date,required_date,disposition,validation_status,approved FROM #new) a
UNION ALL
SELECT 'in NEW not ORIGINAL', COUNT(*) FROM (SELECT taker,salesrep,location_id,customer_id,customer_name,order_no,line_no,item_id,item_desc,qty_open,base_unit,open_value,customer_po_no,order_date,pick_ticket_print_date,required_date,disposition,validation_status,approved FROM #new EXCEPT SELECT taker,salesrep,location_id,customer_id,customer_name,order_no,line_no,item_id,item_desc,qty_open,base_unit,open_value,customer_po_no,order_date,pick_ticket_print_date,required_date,disposition,validation_status,approved FROM #base) b;
-- 2. row counts: must match
SELECT (SELECT COUNT(*) FROM #base) AS original_rows, (SELECT COUNT(*) FROM #new) AS new_rows;
-- 3. transfer_no only on Disp T lines
SELECT disposition, COUNT(*) AS lines_n, SUM(CASE WHEN transfer_no IS NOT NULL THEN 1 ELSE 0 END) AS with_transfer_no FROM #new GROUP BY disposition ORDER BY lines_n DESC;
-- 4. 10 lines WITH a transfer # to click-test
SELECT TOP (10) order_no, line_no, customer_id, transfer_no FROM #new WHERE transfer_no IS NOT NULL ORDER BY order_no DESC;
DROP TABLE #base, #new;
