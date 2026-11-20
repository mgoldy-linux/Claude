-- SA 59579 - validate oe_line_po connection_type 'T' = order line -> transfer (READ-ONLY).
-- Run on the DATA WAREHOUSE (asdwdb01.ahi.local / P21; data through last night). Creates nothing.
-- From discovery: oe_line_po T rows carry po_no = transfer number, po_line_number = transfer line no.

-- 1. Does po_no on T rows really exist as a transfer? (expect ~100% matched; show the misses). T and X both treated as transfer links (CSR ORDERS MISSING XFERS does the same)
SELECT olp.connection_type, COUNT(*) AS t_rows,
       SUM(CASE WHEN th.transfer_no IS NOT NULL THEN 1 ELSE 0 END) AS matched_transfer_hdr,
       SUM(CASE WHEN th.transfer_no IS NULL     THEN 1 ELSE 0 END) AS no_transfer
FROM   oe_line_po olp
LEFT JOIN transfer_hdr th ON th.transfer_no = olp.po_no
WHERE  olp.connection_type IN ('T','X')
GROUP  BY olp.connection_type;

-- 2. Same, plus the transfer line (order -> oe_line_po -> transfer_line)
SELECT COUNT(*) AS t_rows,
       SUM(CASE WHEN tl.transfer_no IS NOT NULL THEN 1 ELSE 0 END) AS matched_transfer_line
FROM   oe_line_po olp
LEFT JOIN transfer_line tl ON tl.transfer_no = olp.po_no AND tl.line_no = olp.po_line_number
WHERE  olp.connection_type IN ('T','X');

-- 3. Status flags on T rows (do delete/cancel/completed need filtering?)
SELECT delete_flag, cancel_flag, completed, COUNT(*) AS rows_n
FROM   oe_line_po WHERE connection_type IN ('T','X')
GROUP  BY delete_flag, cancel_flag, completed ORDER BY rows_n DESC;

-- 4. Do transfers deleted in transfer_hdr/transfer_line still have live T rows?
SELECT th.delete_flag AS hdr_deleted, tl.delete_flag AS line_deleted, COUNT(*) AS rows_n
FROM   oe_line_po olp
JOIN   transfer_hdr  th ON th.transfer_no = olp.po_no
LEFT JOIN transfer_line tl ON tl.transfer_no = olp.po_no AND tl.line_no = olp.po_line_number
WHERE  olp.connection_type IN ('T','X') AND olp.delete_flag = 'N'
GROUP  BY th.delete_flag, tl.delete_flag;

-- 5. MULTIPLES: open Disp T lines (portal filters) with more than one live T link - drives the "which transfer" rule
SELECT n_links, COUNT(*) AS lines_n
FROM  (SELECT oel.oe_line_uid, COUNT(olp.po_no) AS n_links
       FROM   oe_hdr oeh
       JOIN   oe_line oel ON oel.order_no = oeh.order_no
       LEFT JOIN oe_line_po olp ON olp.order_number = oel.order_no AND olp.line_number = oel.line_no
                               AND olp.connection_type IN ('T','X') AND olp.delete_flag = 'N'
       WHERE  oel.disposition = 'T' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N' AND oel.complete = 'N'
         AND  oel.parent_oe_line_uid = 0 AND oeh.rma_flag = 'N' AND oeh.projected_order = 'N'
       GROUP  BY oel.oe_line_uid) x
GROUP  BY n_links ORDER BY n_links;

-- 6. Which dispositions carry T links? (does the link ever exist on non-T lines?)
SELECT oel.disposition, COUNT(*) AS t_links
FROM   oe_line_po olp
JOIN   oe_line oel ON oel.order_no = olp.order_number AND oel.line_no = olp.line_number
WHERE  olp.connection_type IN ('T','X') AND olp.delete_flag = 'N'
GROUP  BY oel.disposition ORDER BY t_links DESC;

-- 7. Index check for the join (order_number, line_number, connection_type)
SELECT i.name, i.type_desc, STRING_AGG(c.name, ', ') WITHIN GROUP (ORDER BY ic.key_ordinal) AS key_cols
FROM   sys.indexes i
JOIN   sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0
JOIN   sys.columns c        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE  i.object_id = OBJECT_ID('dbo.oe_line_po')
GROUP  BY i.name, i.type_desc;

