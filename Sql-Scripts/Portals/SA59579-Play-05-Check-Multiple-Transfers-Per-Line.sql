-- SA 59579 - READ-ONLY. How many open order lines have MORE THAN ONE live transfer, and what are they?
-- Run on P21Dev.allsurfaces.com, database P21Play (same link and filters as asi_view_oe_line_transfer; nothing is changed).
-- Play is a copy of Prod, so this answers the "latest only, or show all?" question for Justine. Re-run on the DW/Prod later if needed.
-- Earlier DW measurement (11/20): 21 of ~3,800 open Disp T lines.
USE P21Play;
SET NOCOUNT ON;

-- Every live transfer link per order line (same joins/filters as the view, but NOT grouped to one row)
IF OBJECT_ID('tempdb..#links') IS NOT NULL DROP TABLE #links;
SELECT  olp.order_number AS order_no,
        olp.line_number  AS line_no,
        olp.po_no        AS transfer_no,
        olp.po_line_number AS transfer_line_no,
        th.complete_flag AS xfer_complete
INTO    #links
FROM    dbo.oe_line_po AS olp
JOIN    dbo.transfer_hdr  AS th ON th.transfer_no = olp.po_no AND th.delete_flag = 'N'
JOIN    dbo.transfer_line AS tl ON tl.transfer_no = olp.po_no AND tl.line_no = olp.po_line_number AND tl.delete_flag = 'N'
WHERE   olp.connection_type IN ('T','X') AND olp.delete_flag = 'N';

-- 1) The open Disp T lines the portals show: how many have 0 / 1 / 2 / 3+ distinct transfers
SELECT  CASE WHEN n.cnt IS NULL THEN '0 (blank)' WHEN n.cnt = 1 THEN '1' WHEN n.cnt = 2 THEN '2' ELSE '3+' END AS transfers_on_line,
        COUNT(*) AS open_T_lines
FROM    dbo.oe_hdr oeh
JOIN    dbo.oe_line oel ON oel.order_no = oeh.order_no
LEFT JOIN (SELECT order_no, line_no, COUNT(DISTINCT transfer_no) AS cnt FROM #links GROUP BY order_no, line_no) n
        ON n.order_no = oel.order_no AND n.line_no = oel.line_no
WHERE   oel.disposition = 'T' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N' AND oel.complete = 'N'
  AND   oel.parent_oe_line_uid = 0 AND oeh.rma_flag = 'N' AND oeh.projected_order = 'N' AND oeh.completed <> 'Y'
GROUP BY CASE WHEN n.cnt IS NULL THEN '0 (blank)' WHEN n.cnt = 1 THEN '1' WHEN n.cnt = 2 THEN '2' ELSE '3+' END
ORDER BY transfers_on_line;

-- 2) The lines with more than one transfer (open Disp T lines only): every transfer number, and whether each is complete.
--    Look here for the "latest vs open only" answer: does the highest number (what the portal shows now) match the open one?
SELECT  oel.order_no, oel.line_no,
        COUNT(DISTINCT l.transfer_no)                                   AS xfer_count,
        STRING_AGG(CAST(l.transfer_no AS varchar(20)) + CASE WHEN l.xfer_complete = 'Y' THEN ' (done)' ELSE ' (open)' END, ', ')
            WITHIN GROUP (ORDER BY l.transfer_no)                       AS transfers,
        MAX(l.transfer_no)                                              AS portal_shows_now
FROM    dbo.oe_hdr oeh
JOIN    dbo.oe_line oel ON oel.order_no = oeh.order_no
JOIN    #links l        ON l.order_no = oel.order_no AND l.line_no = oel.line_no
WHERE   oel.disposition = 'T' AND oel.delete_flag = 'N' AND oel.cancel_flag = 'N' AND oel.complete = 'N'
  AND   oel.parent_oe_line_uid = 0 AND oeh.rma_flag = 'N' AND oeh.projected_order = 'N' AND oeh.completed <> 'Y'
GROUP BY oel.order_no, oel.line_no
HAVING  COUNT(DISTINCT l.transfer_no) > 1
ORDER BY xfer_count DESC, oel.order_no DESC;

-- 3) Same question over ALL live links (open or not): how many order lines ever had more than one transfer
SELECT  COUNT(*) AS lines_with_links,
        SUM(CASE WHEN cnt > 1 THEN 1 ELSE 0 END) AS lines_with_2plus
FROM   (SELECT order_no, line_no, COUNT(DISTINCT transfer_no) AS cnt FROM #links GROUP BY order_no, line_no) x;

-- complete_flag on transfer_hdr is from memory reference_p21_transfer_tables_and_portal_status; it only labels done/open in section 2.
DROP TABLE #links;
