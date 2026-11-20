/*
    asi_view_oe_line_transfer   -- DRAFT, SA 59579, NOT DEPLOYED. Build/test in P21Play first.
    One row per order line that has a live transfer link, giving the transfer number.
    Source: oe_line_po, connection_type IN ('T','X') (po_no = transfer_no, po_line_number = transfer line).
    'X' is also a transfer link: the existing CSR ORDERS MISSING XFERS portal counts both T and X (confirmed 11/20 from its .srd).

    Why a view: portal DataWindow SQL must stay trivial (PB parser) - the join logic lives here and the
    .srd only does LEFT JOIN asi_view_oe_line_transfer ... / selects xfer.transfer_no.

    One row per (order_no, line_no) is REQUIRED so the portals' row counts cannot grow.
    Rule when a line has several live transfers: MAX(transfer_no) = the latest transfer.  <-- CONFIRM with Justine;
    validation query 5 shows how many lines this affects.
    Confirm before deploy (Validate-SA59579 queries 1-4): T rows match transfer_hdr; whether delete/cancel/completed
    flags and transfer_hdr/line delete_flag need filtering.
*/
CREATE OR ALTER VIEW dbo.asi_view_oe_line_transfer
AS
SELECT  olp.order_number AS order_no,
        olp.line_number  AS line_no,
        MAX(olp.po_no)   AS transfer_no
FROM    oe_line_po AS olp
INNER JOIN transfer_hdr AS th
        ON th.transfer_no = olp.po_no
       AND th.delete_flag = 'N'
INNER JOIN transfer_line AS tl
        ON tl.transfer_no = olp.po_no
       AND tl.line_no = olp.po_line_number
       AND tl.delete_flag = 'N'
-- NOT filtering on complete_flag / row_status: the ticket says 'a transfer has been created', and a completed
-- transfer is still created. (MISSING XFERS only counts OPEN transfers - that is its job. CONFIRM with Justine.)
WHERE   olp.connection_type IN ('T','X')
  AND   olp.delete_flag = 'N'
GROUP BY olp.order_number, olp.line_number;
GO
GRANT SELECT ON dbo.asi_view_oe_line_transfer TO p21_application_role;
GRANT SELECT ON dbo.asi_view_oe_line_transfer TO PxxiUser;
GO

