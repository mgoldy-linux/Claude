-- =============================================================================
-- Item-History-Recalc-Sample.sql
-- Server: P21Dev.allsurfaces.com  --  Database: P21BusinessRules (test env, NOT Prod)
--
-- Reproduces what P21 runs when the RECALC box is checked in Item History
-- (captured by Extended Events 11/18/2026, item CBLAP107AC, loc 100, 2026 period 10).
--
-- SAFE TO RUN: everything happens inside a transaction that is ROLLED BACK at the end,
-- so nothing is saved. Compare the BEFORE and AFTER result sets to see what changes.
-- To keep the result instead, change ROLLBACK to COMMIT (test environment only).
-- =============================================================================
USE P21BusinessRules;
SET NOCOUNT ON;

DECLARE @item_id   varchar(40) = 'CBLAP107AC';
DECLARE @location  int         = 100;
DECLARE @year      smallint    = 2026;
DECLARE @period    smallint    = 10;      -- the period whose Recalc box was checked

DECLARE @inv_mast_uid int = (SELECT inv_mast_uid FROM inv_mast WHERE item_id = @item_id AND delete_flag = 'N');

BEGIN TRAN;

-- BEFORE
SELECT 'BEFORE' AS stage, dp.year_for_period, dp.period, u.inv_period_usage AS actual_usage,
       u.forecast_usage, u.forecast_deviation_percentage, u.mean_absolute_percent_error,
       u.filtered_usage, u.edited, u.date_last_modified
FROM inv_period_usage u
JOIN demand_period dp ON dp.demand_period_uid = u.demand_period_uid
WHERE u.inv_mast_uid = @inv_mast_uid AND u.location_id = @location
ORDER BY dp.year_for_period DESC, dp.period DESC;

-- Call 1: Forecast Usage mode (3032)  -- the same arguments P21 sent
EXEC p21_inventory_forecast_usage_update
      @iCurrentYear = @year, @iCurrentPeriod = @period,
      @decHighVelocityLevel = 350.0, @decMidVelocityLevel = 36.0,
      @iHighVelocityPeriods = 4, @iMidVelocityPeriods = 6, @iLowVelocityPeriods = 9,
      @sCompanyID = '1', @iPeriodsInYear = 12, @iPeriodsInMAD = 6, @iDeviationsFromNorm = 4,
      @iUsageCalcMode = 3032, @sDRPMode = 'N',
      @iInvMastUID = @inv_mast_uid, @iLocationID = @location;

-- Call 2: Recalc Filtered Usage mode (3033)
EXEC p21_inventory_forecast_usage_update
      @iCurrentYear = @year, @iCurrentPeriod = @period,
      @decHighVelocityLevel = 350.0, @decMidVelocityLevel = 36.0,
      @iHighVelocityPeriods = 4, @iMidVelocityPeriods = 6, @iLowVelocityPeriods = 9,
      @sCompanyID = '1', @iPeriodsInYear = 12, @iPeriodsInMAD = 6, @iDeviationsFromNorm = 4,
      @iUsageCalcMode = 3033, @sDRPMode = 'N',
      @iInvMastUID = @inv_mast_uid, @iLocationID = @location;

-- AFTER
SELECT 'AFTER' AS stage, dp.year_for_period, dp.period, u.inv_period_usage AS actual_usage,
       u.forecast_usage, u.forecast_deviation_percentage, u.mean_absolute_percent_error,
       u.filtered_usage, u.edited, u.date_last_modified
FROM inv_period_usage u
JOIN demand_period dp ON dp.demand_period_uid = u.demand_period_uid
WHERE u.inv_mast_uid = @inv_mast_uid AND u.location_id = @location
ORDER BY dp.year_for_period DESC, dp.period DESC;

ROLLBACK TRAN;   -- nothing saved
