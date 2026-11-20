-- SA 59579 (DRAFT, Play only): MY OPEN ORDERS V2 (portal OPEN ORDERS MINE, DataWindow my_open_orders_v2) + Transfer #.
-- Retrieve SQL for the .srd = the live Prod/Play query (files identical, MD5 344071B6) with TWO additions:
--   1. xfer.transfer_no as the LAST select column (DataWindow binds by position; layout puts it right after Disp.)
--   2. LEFT JOIN asi_view_oe_line_transfer (one row per order line; Disp T only) - cannot multiply rows.
-- Verified on Play as JHAMILTON: 510 rows = 510, EXCEPT 0/0, 57 of 312 Disp T lines show a transfer #; +0.8% reads, +3% CPU.
-- Requires step 1 (asi_view_oe_line_transfer). Keep this SQL as is: it is already near PowerBuilder's parser limit.
DECLARE @userflast AS VARCHAR(40) = '<user_id>'
DECLARE @sid AS INTEGER = ISNULL((SELECT users_ud.salesrep_id FROM users_ud WITH(NOLOCK) WHERE users_ud.id = @userflast),999999)

SELECT taker.name AS taker, 
	sr.salesrep_name AS salesrep, 
	oo.location_id, 
	oo.customer_id, 
	oo.customer_name, 
	oo.order_no, 
	oo.line_no, 
	oo.item_id, 
	oo.item_desc, 
	oo.qty_open, oo.base_unit, 
	oo.open_value, 
	oo.po_no AS customer_po_no, 
	oo.order_date, pt.print_date AS pick_ticket_print_date, oel.required_date,
	case 
		when olpd.promise_date is null then olpd.original_promise_date
		else olpd.promise_date
	end[promise_date],
	oo.disposition, oo.validation_status, oo.approved,
    xfer.transfer_no

FROM asi_view_open_orders AS oo
INNER JOIN oe_line AS oel ON oo.order_no = oel.order_no AND oo.line_no = oel.line_no
INNER JOIN oe_hdr AS oeh ON oeh.order_no = oo.order_no
INNER JOIN inv_mast AS im ON oo.inv_mast_uid = im.inv_mast_uid
LEFT JOIN users AS taker ON taker.id = oo.taker
LEFT JOIN (SELECT oept.order_no, oeptd.oe_line_no, MAX(oept.print_date) AS print_date
	FROM oe_pick_ticket AS oept 
	LEFT JOIN oe_pick_ticket_detail AS oeptd ON oeptd.pick_ticket_no = oept.pick_ticket_no
	WHERE oept.delete_flag = 'N' AND oept.printed_flag = 'Y' 
	GROUP BY oept.order_no, oeptd.oe_line_no) AS pt 
		ON pt.order_no = oo.order_no AND pt.oe_line_no = oo.line_no
LEFT JOIN kb_view_salesrep AS sr ON COALESCE(oo.updated_salesrep_id,oo.oe_salesrep_id,0) = CONVERT(VARCHAR(16),sr.salesrep_id)
LEFT JOIN contacts AS manager_contact ON manager_contact.id = dbo.kb_fn_get_sales_manager(sr.salesrep_id, im.commission_class_id, NULL)
join oe_line_promise_date olpd
on oel.oe_line_uid = olpd.oe_line_uid
LEFT JOIN asi_view_oe_line_transfer AS xfer ON xfer.order_no = oo.order_no AND xfer.line_no = oo.line_no AND oo.disposition = 'T'

WHERE (	-- Viewer placed the order
	oo.taker = @userflast
	-- Viewer is the salesrep (oe or updated)
	OR sr.salesrep_id = @sid
	-- Viewer is the sales manager (of the oe or updated salesrep)
	OR manager_contact.id = CONVERT(VARCHAR(16), @sid)
	-- Viewer is the product manager
	OR @userflast = dbo.kb_fn_get_product_manager(oo.inv_mast_uid) )


