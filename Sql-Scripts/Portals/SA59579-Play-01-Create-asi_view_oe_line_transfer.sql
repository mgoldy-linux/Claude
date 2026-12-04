-- SA 59579 - STEP 1 of the Play build: the order-line -> transfer lookup view.
-- Run on P21Dev.allsurfaces.com, database P21Play ONLY. Prod gets it later, in the deploy guide, BEFORE any .srd.
-- Creates ONE view; nothing else is touched. CREATE OR ALTER = safe to re-run.
-- Validated on the data warehouse 2026-11-20 (see Validate-SA59579-OrderLine-Transfer-Link.sql):
--   T + X links: 174,309 rows, 100% match transfer_hdr AND transfer_line; 448 live links point at a deleted
--   transfer line/header (filtered out below); links sit mostly on completed transfers, so NO completed filter.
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

-- ---- checks (read-only) ----
-- A. duplicate (order, line, transfer) keys must be ZERO
SELECT COUNT(*) AS dup_keys FROM (SELECT order_no, line_no, transfer_no FROM dbo.asi_view_oe_line_transfer
                                  GROUP BY order_no, line_no, transfer_no HAVING COUNT(*) > 1) d;

-- B. open Disp T lines (the CSR Open Order Team filters): how many now show a transfer #
SELECT COUNT(*)                                             AS open_T_lines,
       SUM(CASE WHEN x.transfer_no IS NOT NULL THEN 1 ELSE 0 END) AS with_transfer_no,
       SUM(CASE WHEN x.transfer_no IS NULL     THEN 1 ELSE 0 END) AS blank
FROM   dbo.oe_hdr oeh
JOIN   dbo.oe_line oel ON oel.order_no = oeh.order_no
LEFT JOIN dbo.asi_view_oe_line_transfer x ON x.order_no = oel.order_no AND x.line_no = oel.line_no
WHERE  oel.disposition = 'T' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N' AND oel.complete = 'N'
  AND  oel.parent_oe_line_uid = 0 AND oeh.rma_flag = 'N' AND oeh.projected_order = 'N' AND oeh.completed <> 'Y';

-- C. pick 5 lines WITH a number to click-test in the portal
SELECT TOP (5) oel.order_no, oel.line_no, x.transfer_no
FROM   dbo.oe_line oel
JOIN   dbo.asi_view_oe_line_transfer x ON x.order_no = oel.order_no AND x.line_no = oel.line_no
WHERE  oel.disposition = 'T' AND oel.complete = 'N' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N'
ORDER BY oel.order_no DESC;
