SET NOCOUNT ON;
DECLARE @from datetime = '{{FROM}}';
DECLARE @to   datetime = '{{TO}}';

;WITH h AS (
    SELECT  oh.order_no, oh.date_created, oh.location_id, oh.customer_id, oh.taker, oh.job_name, oh.rma_flag, oh.company_id
    FROM    dbo.oe_hdr oh
    WHERE   oh.date_created >= @from AND oh.date_created < @to
      AND   oh.delete_flag = 'N'
      AND   oh.completed <> 'T'
),
tot AS (
    SELECT  ol.order_no
          , std_total = SUM(ROUND((ol.unit_price * (ol.qty_ordered - ol.qty_canceled)) / NULLIF(ol.pricing_unit_size, 0), 2))
          , rma_total = SUM(ROUND((ol.unit_price * (-1 * ol.qty_ordered - ol.qty_canceled)) / NULLIF(ol.pricing_unit_size, 0), 2))
    FROM    dbo.oe_line ol
    JOIN    h ON h.order_no = ol.order_no
    JOIN    dbo.inv_mast im ON im.inv_mast_uid = ol.inv_mast_uid AND im.product_type <> 'B'
    WHERE   ol.parent_oe_line_uid = 0 AND ol.delete_flag <> 'Y'
    GROUP BY ol.order_no
)
SELECT  alert_date       = CAST(h.date_created AS date)
      , created_at       = h.date_created
      , order_no         = h.order_no
      , customer_id      = h.customer_id
      , customer_name    = a.name
      , location_id      = h.location_id
      , location_name    = loc.location_name
      , order_taker      = ISNULL(u.name, h.taker)
      , job_name         = ISNULL(h.job_name, '')
      , line_no          = ol.line_no
      , item_id          = im.item_id
      , item_description = im.item_desc
      , product_group    = ISNULL(ol.product_group_id, '')
      , order_qty        = ol.unit_quantity
      , uom              = ol.unit_of_measure
      , sell_price       = CAST(ISNULL(ol.unit_price, 0) AS decimal(19,2))
      , unit_mac         = CAST(COALESCE(il.moving_average_cost * ol.pricing_unit_size, 0) AS decimal(19,2))
      , unit_std_cost    = CAST(COALESCE(il.standard_cost * ol.pricing_unit_size, 0) AS decimal(19,2))
      , unit_supplier    = CAST(COALESCE(COALESCE(NULLIF(isl.loc_cost, 0), isup.cost) * ol.pricing_unit_size, 0) AS decimal(19,2))
      , pct_off_mac      = CAST(x.pct_mac AS decimal(19,2))
      , pct_off_std      = CAST(x.pct_std AS decimal(19,2))
      , line_extended    = CAST(ISNULL(ol.extended_price, 0) AS decimal(19,2))
      , ext_std_cost     = CAST(x.ext_std AS decimal(19,2))
      , order_total      = CAST(x.total_amount AS decimal(19,2))
      , price_overridden = ISNULL(ol.manual_price_overide, '')
      , primary_rep      = LTRIM(RTRIM(ISNULL(pc.first_name, '') + ' ' + ISNULL(pc.last_name, '')))
      , primary_rep_id   = osr.salesrep_id
      , commclass_rep    = LTRIM(RTRIM(ISNULL(mc.first_name, '') + ' ' + ISNULL(mc.last_name, '')))
      , commclass_rep_id = cc.salesrep_id
      , commclass_rep_has_email = CASE WHEN mc.email_address LIKE '%_@_%._%' AND mc.email_address NOT LIKE '%@alltileccs.com' THEN 'Y' ELSE 'N' END
      , a104_team        = CASE WHEN x2.is_main = 1 AND x2.lmf = 'Y' THEN 'Y' ELSE 'N' END
      , a105_purchasing  = CASE WHEN x2.is_main = 1 AND x.pct_mac < 5 THEN 'Y' ELSE 'N' END
      , a106_pad_team    = CASE WHEN x2.is_pad = 1 AND (x.pct_mac < -5 OR x.pct_std < -5) THEN 'Y' ELSE 'N' END
      , a107_pad_purch   = CASE WHEN x2.is_pad = 1 AND x.pct_mac < -5 THEN 'Y' ELSE 'N' END
      , std_gt_supplier  = CASE WHEN COALESCE(NULLIF(isl.loc_cost, 0), isup.cost, 0) > 0
                                 AND il.standard_cost > COALESCE(NULLIF(isl.loc_cost, 0), isup.cost) THEN 'Y' ELSE 'N' END
FROM        h
JOIN        tot ON tot.order_no = h.order_no
JOIN        dbo.oe_line ol            ON ol.order_no = h.order_no AND ol.delete_flag = 'N'
JOIN        dbo.inv_mast im           ON im.inv_mast_uid = ol.inv_mast_uid AND im.product_type <> 'B'
JOIN        dbo.address a             ON a.id = h.customer_id
JOIN        dbo.oe_hdr_salesrep osr   ON osr.order_number = h.order_no AND osr.primary_salesrep = 'Y'
LEFT JOIN   dbo.users u               ON u.id = h.taker
LEFT JOIN   dbo.location loc          ON loc.location_id = h.location_id
LEFT JOIN   dbo.inv_loc il            ON il.inv_mast_uid = ol.inv_mast_uid AND il.location_id = ol.source_loc_id
LEFT JOIN   dbo.inventory_supplier isup ON isup.inv_mast_uid = im.inv_mast_uid AND isup.supplier_id = il.primary_supplier_id AND isup.delete_flag = 'N'
LEFT JOIN   dbo.inventory_supplier_x_loc isl ON isl.inventory_supplier_uid = isup.inventory_supplier_uid AND isl.location_id = ol.source_loc_id
LEFT JOIN   dbo.contacts pc           ON pc.id = osr.salesrep_id
LEFT JOIN   dbo.asi_table_customer_comclass_salesrep cc
                                      ON cc.customer_id = h.customer_id AND cc.commission_class_id = im.commission_class_id AND cc.row_status_flag = 704
LEFT JOIN   dbo.contacts mc           ON mc.id = cc.salesrep_id
CROSS APPLY (SELECT
                pct_mac = CASE WHEN ISNULL(ol.unit_price, 0) = 0 THEN 0
                               ELSE (ol.unit_price - COALESCE(il.moving_average_cost * ol.pricing_unit_size, 0)) / ol.unit_price * 100 END,
                pct_std = CASE WHEN ISNULL(ol.unit_price, 0) = 0 THEN 0
                               ELSE (ol.unit_price - COALESCE(il.standard_cost * ol.pricing_unit_size, 0)) / ol.unit_price * 100 END,
                ext_std = COALESCE(il.standard_cost / NULLIF(ol.pricing_unit_size, 0) * ol.unit_quantity * ol.unit_size, 0),
                total_amount = CASE h.rma_flag WHEN 'Y' THEN tot.rma_total ELSE tot.std_total END
            ) x
CROSS APPLY (SELECT
                lmf = CASE WHEN ISNULL(ol.unit_price, 0) = 0 THEN 'N'
                           WHEN x.pct_mac < 5 OR x.pct_std < 5 THEN 'Y' ELSE 'N' END,
                is_main = CASE WHEN ISNULL(ol.product_group_id, '') NOT IN ('OCHARGE','SAMPLES','PAD','SURFACE') THEN 1 ELSE 0 END,
                is_pad  = CASE WHEN ISNULL(ol.product_group_id, '') = 'PAD' THEN 1 ELSE 0 END
            ) x2
WHERE   x.total_amount > 1000
  AND   h.customer_id NOT IN (3021352, 3023035, 3023036)
  AND   ISNULL(a.corp_address_id, 0) <> 1046538
  AND   ISNULL(u.name, '') NOT LIKE '%ESTORE%'
  AND   ISNULL(h.job_name, '') NOT LIKE '%CLOSEOUT%'
  AND   ISNULL(h.job_name, '') NOT LIKE '%E&O%'
  AND   ISNULL(h.rma_flag, 'N') <> 'Y'
  AND   x.ext_std > 500
  AND ( (x2.is_main = 1 AND (x2.lmf = 'Y' OR x.pct_mac < 5))
     OR (x2.is_pad  = 1 AND (x.pct_mac < -5 OR x.pct_std < -5)) )
ORDER BY h.order_no, ol.line_no;
