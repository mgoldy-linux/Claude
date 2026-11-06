-- asi_view_invoice_line: superset of the Prod (locked_salesrep_id) and Dev 10/13 (oe_salesrep_id) versions.
-- Reconstructed 2026-11-06 - no script was saved when the view was first created (7/20/2026).
-- NOT YET RUN. updated_salesrep_id = invoice_line_ud (Prod behavior); Dev's oe_line_ud value is oe_updated_salesrep_id.

GO
CREATE OR ALTER VIEW dbo.asi_view_invoice_line
AS
SELECT invoice_line.*,
	' ' upgrade_desc,
	' ' trans_ref_no,
	' ' discount,
	' 'list_price,
	' 'tb_fee_type,
	' ' qty_backordered,
	' ' home_currency_amt,
	CASE
		WHEN invoice_line.unit_price is null  OR ( invoice_line.unit_price = 0 ) OR ( currency_line.exchange_rate is null ) THEN invoice_line.unit_price
		WHEN currency_line.exchange_rate <= 0  THEN NULL
		ELSE invoice_line.unit_price / currency_line.exchange_rate 
	END AS unit_price_home,

	CASE
		WHEN invoice_line.extended_price is null  OR ( invoice_line.extended_price = 0 ) OR ( currency_line.exchange_rate is null ) THEN invoice_line.extended_price
		WHEN currency_line.exchange_rate <= 0  THEN NULL
		ELSE invoice_line.extended_price / currency_line.exchange_rate 
	END AS extended_price_home,

	CASE
		WHEN invoice_line.cogs_amount is null  OR ( invoice_line.cogs_amount = 0 ) OR ( currency_line.exchange_rate is null ) THEN invoice_line.cogs_amount
		WHEN currency_line.exchange_rate <= 0 THEN NULL
		ELSE invoice_line.cogs_amount / currency_line.exchange_rate 
	END AS cogs_amount_home,

	CASE
		WHEN invoice_line.sales_cost is null  OR ( invoice_line.sales_cost = 0 ) OR ( currency_line.exchange_rate is null ) THEN invoice_line.sales_cost
		WHEN currency_line.exchange_rate <= 0  THEN NULL
		ELSE invoice_line.sales_cost / currency_line.exchange_rate 
	END AS sales_cost_home,

	CASE
		WHEN invoice_line.commission_cost is null  OR ( invoice_line.commission_cost = 0 ) OR ( currency_line.exchange_rate is null ) THEN invoice_line.commission_cost
		WHEN currency_line.exchange_rate <= 0  THEN NULL
		ELSE invoice_line.commission_cost / currency_line.exchange_rate 
	END AS commission_cost_home,

	CASE
		WHEN invoice_line.other_cost is null  OR ( invoice_line.other_cost = 0 ) OR ( currency_line.exchange_rate is null ) THEN invoice_line.other_cost
		WHEN currency_line.exchange_rate <= 0  THEN NULL
		ELSE invoice_line.other_cost / currency_line.exchange_rate 
	END AS other_cost_home,
	------------------ 01/14/2013 Feature 52163 -----------------------------
	CASE
		WHEN invoice_line.tax_amount_paid_on_dp_applied is null  OR ( invoice_line.tax_amount_paid_on_dp_applied = 0 ) OR ( currency_line.exchange_rate is null ) THEN 							invoice_line.tax_amount_paid_on_dp_applied
		WHEN currency_line.exchange_rate <= 0  THEN NULL
		ELSE invoice_line.tax_amount_paid_on_dp_applied / currency_line.exchange_rate 
		END AS tax_amt_pd_on_dp_applied_home,
	invoice_line_ud.locked_salesrep_id,
	invoice_line_ud.updated_salesrep_id,
	oe_line_ud.oe_salesrep_id,
	oe_line_ud.updated_salesrep_id AS oe_updated_salesrep_id
FROM invoice_line WITH (NOLOCK)
INNER JOIN invoice_hdr WITH (NOLOCK) ON invoice_hdr.invoice_no = invoice_line.invoice_no
LEFT JOIN invoice_line_ud WITH (NOLOCK) ON invoice_line_ud.invoice_no = invoice_line.invoice_no AND invoice_line_ud.line_no = invoice_line.line_no
LEFT JOIN oe_line_ud WITH (NOLOCK) ON invoice_line.order_no = oe_line_ud.order_no and invoice_line.line_no = oe_line_ud.line_no
LEFT JOIN currency_line WITH (NOLOCK) ON currency_line.currency_line_uid = invoice_hdr.currency_line_uid
GO

