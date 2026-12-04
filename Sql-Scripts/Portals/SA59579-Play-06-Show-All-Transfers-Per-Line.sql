-- SA 59579 - STEP 6 (Play only): show EVERY transfer on a line (Justine 12/3), one row per transfer, still clickable.
-- Run on P21Dev.allsurfaces.com, database P21Play. Changes TWO views (CREATE OR ALTER = safe to re-run, keeps grants):
--   1. asi_view_oe_line_transfer  - was one row per line (highest transfer); now one row per (order, line, transfer). Used by Back Order ALL + MINE.
--   2. asi_view_csr_open_orders   - Team view; the transfer_no OUTER APPLY now returns every transfer instead of MAX.
-- No .srd, drill-row or InfoMaker change: the column is still transfer_no, still last. Portal row counts rise only for lines with
-- several transfers (Play: Team +7, Back Order ALL +22). Lines with no transfer still show once, blank.
-- Measured on Play (EXCEPT 0 both ways, ignoring transfer_no, so ONLY extra rows are added): Team reads +5%, CPU 0.32 -> 0.57 s warm;
-- Back Order ALL reads -10% (380k -> 341k); MINE reads -1%.
-- ROLLBACK: re-run Portals\SA-59579 (git 381ad13) versions: Sql-Scripts\Portals\SA59579-Play-01 and -02 at commit 381ad13 / 32e853c
--           (git show 381ad13:Sql-Scripts/Portals/SA59579-Play-01-Create-asi_view_oe_line_transfer.sql), or the SA-48732 Team view for Team.
USE P21Play;
GO
CREATE OR ALTER VIEW dbo.asi_view_oe_line_transfer
AS
-- One row per TRANSFER on an order line (order_no, line_no, transfer_no). 12/3: Justine wants every transfer shown, so a line with
-- several live transfers appears once per transfer in the portal (rare: 17 of 3,167 open Disp T lines on the DW). DISTINCT: a transfer can be linked twice.
SELECT DISTINCT olp.order_number AS order_no,
        olp.line_number  AS line_no,
        olp.po_no        AS transfer_no
FROM    dbo.oe_line_po AS olp
INNER JOIN dbo.transfer_hdr AS th
        ON th.transfer_no = olp.po_no
       AND th.delete_flag = 'N'
INNER JOIN dbo.transfer_line AS tl
        ON tl.transfer_no = olp.po_no
       AND tl.line_no     = olp.po_line_number
       AND tl.delete_flag = 'N'
WHERE   olp.connection_type IN ('T','X')   -- both are transfer links (CSR ORDERS MISSING XFERS counts both)
  AND   olp.delete_flag = 'N'
;
GO
GRANT SELECT ON dbo.asi_view_oe_line_transfer TO p21_application_role;
GRANT SELECT ON dbo.asi_view_oe_line_transfer TO PxxiUser;
GO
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
-- SA 59579: transfer # only for Disposition T lines, ONE ROW PER TRANSFER (Justine 12/3: show every transfer on the line).
-- A line with several live transfers therefore appears once per transfer (17 of 3,167 open Disp T lines on the DW, +22 rows);
-- a line with none still gets one row with a NULL transfer. DISTINCT because a transfer can be linked to the same line twice.
-- Measured on Play vs the one-row (MAX) version: reads +5%, CPU 0.32 s -> 0.57 s warm; every old row is still returned (EXCEPT 0).
-- Same link rules as asi_view_oe_line_transfer: connection_type T and X, transfer header and line not deleted.
OUTER APPLY (
        SELECT DISTINCT olp.po_no AS transfer_no
        FROM dbo.oe_line_po AS olp
        INNER JOIN dbo.transfer_hdr AS th
            ON th.transfer_no = olp.po_no
           AND th.delete_flag = 'N'
        INNER JOIN dbo.transfer_line AS tl
            ON tl.transfer_no = olp.po_no
           AND tl.line_no = olp.po_line_number
           AND tl.delete_flag = 'N'
        WHERE oel.disposition = 'T'
          AND olp.order_number = oel.order_no
          AND olp.line_number = oel.line_no
          AND olp.connection_type IN ('T','X')
          AND olp.delete_flag = 'N'
    ) AS xfer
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
GRANT SELECT ON dbo.asi_view_csr_open_orders TO p21_application_role;
GRANT SELECT ON dbo.asi_view_csr_open_orders TO PxxiUser;
GO

-- ---- checks (read-only) ----
-- A. duplicate (order, line, transfer) keys must be ZERO
SELECT COUNT(*) AS dup_keys FROM (SELECT order_no, line_no, transfer_no FROM dbo.asi_view_oe_line_transfer
                                  GROUP BY order_no, line_no, transfer_no HAVING COUNT(*) > 1) d;
-- B. open Disp T lines: how many have more than one transfer, and how many extra portal rows that adds
SELECT COUNT(*) AS lines_with_several_transfers, SUM(n - 1) AS extra_rows
FROM (SELECT x.order_no, x.line_no, COUNT(*) AS n
      FROM dbo.asi_view_oe_line_transfer x
      JOIN dbo.oe_line oel ON oel.order_no = x.order_no AND oel.line_no = x.line_no
      JOIN dbo.oe_hdr oeh ON oeh.order_no = oel.order_no
      WHERE oel.disposition = 'T' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N' AND oel.complete = 'N'
        AND oel.parent_oe_line_uid = 0 AND oeh.rma_flag = 'N' AND oeh.projected_order = 'N' AND oeh.completed <> 'Y'
      GROUP BY x.order_no, x.line_no HAVING COUNT(*) > 1) m;
-- C. the three examples sent to Justine: expect 2 rows for 6230847 line 2, 2 for 6226259 line 2, 2-3 for 6237661 lines 4-6
SELECT order_no, line_no, transfer_no FROM dbo.asi_view_oe_line_transfer
WHERE (order_no = 6230847 AND line_no = 2) OR (order_no = 6226259 AND line_no = 2) OR (order_no = 6237661 AND line_no IN (4,5,6))
ORDER BY order_no, line_no, transfer_no;
-- D. the Team view shows the same example (one row per transfer)
SELECT order_no, line_no, transfer_no FROM dbo.asi_view_csr_open_orders
WHERE (order_no = 6230847 AND line_no = 2) OR (order_no = 6226259 AND line_no = 2) OR (order_no = 6237661 AND line_no IN (4,5,6))
ORDER BY order_no, line_no, transfer_no;