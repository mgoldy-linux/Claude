-- SA 57563 side question: why does a direct item_uom join differ from kb_fn_packaging_convert on 162 open PO lines?
-- Read-only. Same population as the br_open_po_v1 portal (open PO lines, no location filter).
-- OLD  = dbo.kb_fn_packaging_convert(item_id, qty, default_sales_unit, pricing_unit)            (returns FLOAT)
-- NEW  = qty * from_unit_size / to_unit_size via direct p21_view_item_uom joins on inv_mast_uid  (returns decimal)
-- Shows only lines where OLD and NEW differ for qty_ordered OR qty_received (NULL-safe), with the unit sizes
-- and how many item_uom rows each unit has, so the cause (precision vs missing/duplicate UOM) is visible.

;WITH lines AS (
    SELECT
        l.po_no, l.line_no, l.inv_mast_uid, ic.item_id,
        ic.default_sales_unit AS from_unit, l.pricing_unit AS to_unit,
        l.qty_ordered, l.qty_received
    FROM p21_view_po_line l
    LEFT JOIN p21_view_po_hdr h ON l.po_no = h.po_no
    LEFT JOIN kb_view_item_classifications_loc100 AS ic ON l.inv_mast_uid = ic.inv_mast_uid
    WHERE h.complete = 'N' AND l.complete = 'N' AND h.delete_flag = 'N' AND l.delete_flag = 'N'
      AND ISNULL(h.po_type, '') <> 'Q' AND ISNULL(h.po_type, '') <> 'D'
),
cmp AS (
    SELECT
        x.*,
        fu.unit_size AS from_unit_size,
        tu.unit_size AS to_unit_size,
        (SELECT COUNT(*) FROM p21_view_item_uom u WHERE u.inv_mast_uid = x.inv_mast_uid AND u.unit_of_measure = x.from_unit AND u.delete_flag = 'N') AS from_uom_rows,
        (SELECT COUNT(*) FROM p21_view_item_uom u WHERE u.inv_mast_uid = x.inv_mast_uid AND u.unit_of_measure = x.to_unit   AND u.delete_flag = 'N') AS to_uom_rows,
        dbo.kb_fn_packaging_convert(x.item_id, x.qty_ordered,  x.from_unit, x.to_unit) AS old_qty_ordered,
        x.qty_ordered  * fu.unit_size / tu.unit_size                                      AS new_qty_ordered,
        dbo.kb_fn_packaging_convert(x.item_id, x.qty_received, x.from_unit, x.to_unit) AS old_qty_received,
        x.qty_received * fu.unit_size / tu.unit_size                                      AS new_qty_received
    FROM lines x
    LEFT JOIN p21_view_item_uom fu ON fu.inv_mast_uid = x.inv_mast_uid AND fu.unit_of_measure = x.from_unit AND fu.delete_flag = 'N'
    LEFT JOIN p21_view_item_uom tu ON tu.inv_mast_uid = x.inv_mast_uid AND tu.unit_of_measure = x.to_unit   AND tu.delete_flag = 'N'
)
SELECT
    po_no, line_no, item_id, from_unit, to_unit, from_unit_size, to_unit_size, from_uom_rows, to_uom_rows,
    qty_ordered, old_qty_ordered, new_qty_ordered,
    qty_received, old_qty_received, new_qty_received,
    CAST(new_qty_ordered AS FLOAT) - old_qty_ordered AS ordered_delta
FROM cmp
WHERE NOT (ISNULL(CAST(old_qty_ordered  AS DECIMAL(38,10)), -1) = ISNULL(CAST(new_qty_ordered  AS DECIMAL(38,10)), -1)
       AND ISNULL(CAST(old_qty_received AS DECIMAL(38,10)), -1) = ISNULL(CAST(new_qty_received AS DECIMAL(38,10)), -1))
   OR old_qty_ordered <> new_qty_ordered OR old_qty_received <> new_qty_received
ORDER BY item_id, po_no, line_no;
