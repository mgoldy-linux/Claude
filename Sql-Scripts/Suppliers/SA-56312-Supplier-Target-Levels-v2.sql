-- SA 56312 v2: supplier-level (header) targets from dbo.supplier - one row per supplier, no location.
-- Source query of 'SA 56312 -Supplier Data Query sample v2.xlsx' (Power Query, DW asdwdb01 / P21).
-- Rows where either target is set (74 on 2026-11-04; both set = 25). Change OR to AND for "both set".
SELECT s.supplier_id, s.supplier_name, s.review_cycle, s.average_lead_time,
       s.control_value, s.target_value, s.freight_control_value, s.freight_target_value
FROM dbo.supplier s
WHERE s.target_value > 0 OR s.freight_target_value > 0
ORDER BY s.supplier_name
