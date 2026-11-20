-- SA 59579 - how does an order line (Disposition T) point at its transfer? (READ-ONLY discovery)
-- Run on the DATA WAREHOUSE first (asdwdb01.ahi.local / P21, data through last night). Do NOT create objects there.
-- Lead: the Back Order portal already joins kb_view_oe_line_po (connection_type 'P','V' = PO / vessel PO);
--       transfer links probably live in the same oe_line_po family under another connection_type, or on transfer_line.

-- 1. Which connection types exist, and what do they hang off? (look for a transfer type, e.g. 'T')
SELECT connection_type, COUNT(*) AS rows_n
FROM   oe_line_po
GROUP  BY connection_type
ORDER  BY rows_n DESC;

-- 2. Columns that could name an order / line on the transfer side
SELECT t.name AS tbl, c.name AS col
FROM   sys.tables t JOIN sys.columns c ON c.object_id = t.object_id
WHERE  t.name IN ('transfer_hdr','transfer_line','oe_line_po','oe_line','oe_line_ud','transfer_line_ud','transfer_hdr_ud')
  AND (c.name LIKE '%order%' OR c.name LIKE '%oe_line%' OR c.name LIKE '%transfer%' OR c.name LIKE '%source%' OR c.name LIKE '%connect%')
ORDER  BY t.name, c.column_id;

-- 3. Sample: open Disp T lines (same filters as the portal), newest first
SELECT TOP (25) oeh.order_no, oel.line_no, oel.oe_line_uid, oel.disposition, oeh.location_id, oel.required_date
FROM   oe_hdr oeh
JOIN   oe_line oel ON oel.order_no = oeh.order_no
WHERE  oel.disposition = 'T' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N' AND oel.complete = 'N'
  AND  oel.parent_oe_line_uid = 0 AND oeh.rma_flag = 'N' AND oeh.projected_order = 'N'
ORDER  BY oeh.order_no DESC;

-- 4. For those lines, what does oe_line_po say? (replace the order list or run as-is)
SELECT TOP (50) olp.*
FROM   oe_line_po olp
WHERE  olp.order_number IN (SELECT TOP (25) oeh.order_no FROM oe_hdr oeh JOIN oe_line oel ON oel.order_no = oeh.order_no
                            WHERE oel.disposition = 'T' AND oel.complete = 'N' AND oel.delete_flag = 'N' ORDER BY oeh.order_no DESC)
ORDER  BY olp.order_number, olp.line_number;

-- 5. Dependency chain of the Back Order portal's legacy view (flag: kb_ - retirement candidate)
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.kb_view_oe_line_po')) AS kb_view_oe_line_po_definition;
