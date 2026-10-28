/*==============================================================================
  Funnel-Comclass-Rep-Impact-DW.sql     READ-ONLY. Run vs asdwdb01.ahi.local / P21.

  Measure-Comclass-Rep-Impact-DW.sql returned 526 orders against an expected ~5,000-7,000.
  This counts DISTINCT ORDERS after each filter step (cumulative), using LEFT JOINs so no
  join can silently drop lines, to show exactly where orders disappear.
  Read the output top to bottom; the step with the big drop is the culprit.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;

;WITH ord AS (
  SELECT ol.order_no, order_total = SUM(ISNULL(ol.extended_price,0))
  FROM   dbo.oe_line ol
  WHERE  ol.date_created >= DATEADD(DAY,-120,GETDATE())
  GROUP BY ol.order_no
),
l AS (
  SELECT  ol.order_no
        , s_total   = CASE WHEN ord.order_total > 1000 THEN 1 ELSE 0 END
        , s_hdr     = CASE WHEN oh.order_no IS NOT NULL THEN 1 ELSE 0 END
        , s_prim    = CASE WHEN osr.order_number IS NOT NULL THEN 1 ELSE 0 END
        , s_invloc  = CASE WHEN il.inv_mast_uid IS NOT NULL THEN 1 ELSE 0 END
        , s_notB    = CASE WHEN im.product_type <> 'B' THEN 1 ELSE 0 END
        , s_cust    = CASE WHEN oh.customer_id NOT IN (3021352,3023035,3023036)
                            AND ISNULL(ad.corp_address_id,0) <> 1046538
                            AND ISNULL(oh.taker,'') NOT LIKE '%ESTORE%'
                            AND ISNULL(oh.rma_flag,'N') <> 'Y' THEN 1 ELSE 0 END
        , s_pg      = CASE WHEN ISNULL(ol.product_group_id,'') NOT IN ('OCHARGE','SAMPLES','PAD','SURFACE') THEN 1 ELSE 0 END
        , s_cost500 = CASE WHEN il.standard_cost * ISNULL(ol.unit_quantity,0) > 500 THEN 1 ELSE 0 END
        , s_lowm    = CASE WHEN ISNULL(ol.unit_price,0) <> 0
                            AND ( (ol.unit_price - ISNULL(il.moving_average_cost*ol.pricing_unit_size,0))/ol.unit_price*100 < 5
                               OR (ol.unit_price - ISNULL(il.standard_cost      *ol.pricing_unit_size,0))/ol.unit_price*100 < 5 )
                           THEN 1 ELSE 0 END
  FROM    dbo.oe_line ol
  JOIN    ord ON ord.order_no = ol.order_no
  LEFT JOIN dbo.oe_hdr oh           ON oh.order_no = ol.order_no
  LEFT JOIN dbo.address ad          ON ad.id = oh.customer_id
  LEFT JOIN dbo.inv_mast im         ON im.inv_mast_uid = ol.inv_mast_uid
  LEFT JOIN dbo.inv_loc il          ON il.inv_mast_uid = ol.inv_mast_uid AND il.location_id = ol.source_loc_id
  LEFT JOIN dbo.oe_hdr_salesrep osr ON osr.order_number = ol.order_no AND osr.primary_salesrep = 'Y'
)
SELECT step, orders FROM (
  SELECT 0 n, 'a. orders with any line in last 120d'                 step, COUNT(DISTINCT order_no) orders FROM l
  UNION ALL SELECT 1,'b. + order total > 1000',                         COUNT(DISTINCT CASE WHEN s_total=1 THEN order_no END) FROM l
  UNION ALL SELECT 2,'c. + oe_hdr row exists',                          COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 THEN order_no END) FROM l
  UNION ALL SELECT 3,'d. + primary rep row exists',                     COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 THEN order_no END) FROM l
  UNION ALL SELECT 4,'e. + inv_loc matches source_loc_id',              COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 AND s_invloc=1 THEN order_no END) FROM l
  UNION ALL SELECT 5,'f. + not subtotal item',                          COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 AND s_invloc=1 AND s_notB=1 THEN order_no END) FROM l
  UNION ALL SELECT 6,'g. + customer / ESTORE / RMA exclusions',         COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 AND s_invloc=1 AND s_notB=1 AND s_cust=1 THEN order_no END) FROM l
  UNION ALL SELECT 7,'h. + product group exclusions',                   COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 AND s_invloc=1 AND s_notB=1 AND s_cust=1 AND s_pg=1 THEN order_no END) FROM l
  UNION ALL SELECT 8,'i. + line std cost > 500',                        COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 AND s_invloc=1 AND s_notB=1 AND s_cust=1 AND s_pg=1 AND s_cost500=1 THEN order_no END) FROM l
  UNION ALL SELECT 9,'j. + low margin (either basis)  = my scope',     COUNT(DISTINCT CASE WHEN s_total=1 AND s_hdr=1 AND s_prim=1 AND s_invloc=1 AND s_notB=1 AND s_cust=1 AND s_pg=1 AND s_cost500=1 AND s_lowm=1 THEN order_no END) FROM l
) x ORDER BY n;
GO
