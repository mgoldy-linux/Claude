-- asi_view_invoice_line: P21Dev definition, scripted from SSMS 2026-11-09. Mark's decision 11/9: THIS is the correct version.
-- Salesrep comes from oe_line_ud (oe_salesrep_id, updated_salesrep_id), NOT from an invoice_line column such as
-- locked_salesrep_id: P21 does not update invoice_line after the invoice is created, so oe_line data is preferred.
-- Replaces the reconstructed superset in CREATE-OR-ALTER-VIEW-asi_view_invoice_line.sql (kept for reference, never run).
-- APPLIED 2026-11-09 (Mark) to Prod, Play, Training, Upgrade, BusinessRules; Dev already had it. All 6 verified identical (whitespace-normalized).
-- Pre-check on Prod: no object/job/plan-cache use of locked_salesrep_id via this view (the two kb_proc_*_locked_salesrep_assignments procs use other tables).
-- (The "USE [P21Dev]" line from the SSMS script was removed so it can be run against the env you connect to.) I backed up the P21BRR is there is an issue

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER VIEW [dbo].[asi_view_invoice_line]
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
        WHEN invoice_line.tax_amount_paid_on_dp_applied is null  OR ( invoice_line.tax_amount_paid_on_dp_applied = 0 ) OR ( currency_line.exchange_rate is null ) THEN                             invoice_line.tax_amount_paid_on_dp_applied
        WHEN currency_line.exchange_rate <= 0  THEN NULL
        ELSE invoice_line.tax_amount_paid_on_dp_applied / currency_line.exchange_rate
        END AS tax_amt_pd_on_dp_applied_home,
    oe_line_ud.oe_salesrep_id,
    oe_line_ud.updated_salesrep_id
FROM invoice_line WITH (NOLOCK)
INNER JOIN invoice_hdr WITH (NOLOCK) ON invoice_hdr.invoice_no = invoice_line.invoice_no
LEFT JOIN oe_line_ud WITH (NOLOCK) ON invoice_line.order_no = oe_line_ud.order_no and invoice_line.line_no = oe_line_ud.line_no
LEFT JOIN currency_line WITH (NOLOCK) ON currency_line.currency_line_uid = invoice_hdr.currency_line_uid
GO
