/*==============================================================================
  Check-Play-Alert-110-Test-Candidates.sql     READ-ONLY. Run in SSMS vs P21Play.

  Purpose: before building a test order for alert 110 ("Pricing Review"), find
  an item/location that CAN fire it, and confirm 110/104 are intact in Play.

  110 fires per LINE when route_pricing_only = 'Y' (script 18), i.e. ALL of:
      GM% off MAC       >= 5      -> price >= MAC / 0.95
      GM% off Standard  <  5      -> price <  Std / 0.95
      supplier cost > 0 AND Standard Cost > supplier cost
  plus the alert's own filters: total_amount > 1000, extended_standard_cost > 500,
  new_order = Y, product group NOT IN (OCHARGE, SAMPLES, PAD, SURFACE), etc.
  (104 is the exact complement: route_pricing_only = 'N'.)

  Supplier cost = COALESCE(NULLIF(inventory_supplier_x_loc.loc_cost,0),
                           inventory_supplier.cost) via inv_loc.primary_supplier_id
  -- same expression as script 16. Costs here are per STOCKING unit; the view
  scales by oe_line.pricing_unit_size, so for items where that is not 1 compare
  prices on the ORDER-unit basis (multiply the window by pricing_unit_size).

  Q1  Candidates: stock, MAC < Std, Std > supplier cost, with the sell-price
      window and the qty needed to clear the $500 / $1,000 floors
  Q2  110 and 104 where_clause: route_pricing_only present, Y vs N
  Q3  View in Play still carries the #3 columns (script 16/18) + contract price (11)
  Q4  Filter-grid row counts for 110 vs 104 (trap 10: grid must match clause)
  Q5  Anything sitting in the alert mail queue right now
==============================================================================*/
USE P21Play;
GO
SET NOCOUNT ON;

PRINT '=== Q1: items that can fire 110 (loc 100 / 120, stockable, in stock) ===';
;WITH c AS (
  SELECT  im.item_id
        , il.location_id
        , qty_available = il.qty_on_hand - ISNULL(il.qty_allocated,0)
        , mac  = il.moving_average_cost
        , std  = il.standard_cost
        , sup  = COALESCE(NULLIF(isl.loc_cost,0), isup.cost)
  FROM        dbo.inv_mast im
  JOIN        dbo.inv_loc  il   ON il.inv_mast_uid = im.inv_mast_uid
  LEFT JOIN   dbo.inventory_supplier isup
                                ON isup.inv_mast_uid = im.inv_mast_uid
                               AND isup.supplier_id  = il.primary_supplier_id
                               AND isup.delete_flag  = 'N'
  LEFT JOIN   dbo.inventory_supplier_x_loc isl
                                ON isl.inventory_supplier_uid = isup.inventory_supplier_uid
                               AND isl.location_id = il.location_id
  WHERE       il.location_id IN (100, 120)
    AND       il.stockable = 'Y'
    AND       il.qty_on_hand - ISNULL(il.qty_allocated,0) >= 200
    AND       il.moving_average_cost > 0
    AND       il.standard_cost > il.moving_average_cost
)
SELECT TOP (25)
        item_id, location_id, qty_available
      , mac, std, supplier_cost = sup
      , price_min = CAST(mac / 0.95 AS DECIMAL(19,4))   -- GM% off MAC >= 5
      , price_max = CAST(std / 0.95 AS DECIMAL(19,4))   -- GM% off Std  < 5 (stay below)
      , qty_for_500_std_cost = CEILING(500.01 / std)
FROM    c
WHERE   sup > 0 AND std > sup
  AND   std / 0.95 - mac / 0.95 >= 0.10                 -- window wide enough to price into
ORDER BY qty_available DESC;
GO

PRINT '=== Q2: where_clause route_pricing_only on 110 / 104 ===';
SELECT  ai.alert_implementation_uid, ai.alert_implementation_name, ai.row_status_flag
      , has_route_Y = CASE WHEN CAST(ai.where_clause AS varchar(max)) LIKE '%route_pricing_only = ''Y''%' THEN 'Y' ELSE 'n' END
      , has_route_N = CASE WHEN CAST(ai.where_clause AS varchar(max)) LIKE '%route_pricing_only = ''N''%' THEN 'Y' ELSE 'n' END
      , clause_len  = LEN(CAST(ai.where_clause AS varchar(max)))
      , ai.next_execution_start_point
FROM    dbo.alert_implementation ai
WHERE   ai.alert_implementation_uid IN (104, 110);
GO

PRINT '=== Q3: view definition markers ===';
SELECT  has_supplier_cost  = CASE WHEN d LIKE '%unit_supplier_cost%'           THEN 'Y' ELSE 'MISSING' END
      , has_std_gt_sup     = CASE WHEN d LIKE '%std_cost_exceeds_supplier_cost%' THEN 'Y' ELSE 'MISSING' END
      , has_route_pricing  = CASE WHEN d LIKE '%route_pricing_only%'           THEN 'Y' ELSE 'MISSING' END
      , has_contract_price = CASE WHEN d LIKE '%Contract Price%'               THEN 'Y' ELSE 'MISSING' END
FROM   (SELECT d = OBJECT_DEFINITION(OBJECT_ID('dbo.p21_view_alert_oe_OrderEntry'))) x;
GO

PRINT '=== Q4: Filter-grid rows (Alert_implementation_query), active, 110 vs 104 ===';
SELECT  aiq.alert_implementation_uid
      , grid_rows = COUNT(*)
FROM    dbo.Alert_implementation_query aiq
WHERE   aiq.alert_implementation_uid IN (104, 110)
  AND   aiq.row_status_flag = 704
GROUP BY aiq.alert_implementation_uid;
GO

PRINT '=== Q5: alert mail queue right now ===';
SELECT TOP (20) * FROM dbo.alert_queued_mail ORDER BY 1 DESC;
GO
