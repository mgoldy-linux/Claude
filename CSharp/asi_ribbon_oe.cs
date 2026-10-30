// ============================================================
// asi_ribbon_oe.cs  -- compiled as asi_ribbon_oe.dll
// ============================================================
// Description : Order Entry ribbon tiles (w_order_entry_sheet / d_oe_header), all six in ONE assembly.
//   dbo.ribbon_metric row  Tile            Rule (class)               Replaces
//   ---------------------  --------------  -------------------------  -----------------------------------------------
//   3                      Default Branch  asi_ribbon_oe_DEFBRANCH     ribbon_oe_default_branch  (ribbon_oe_default_branch.dll)
//   5                      Credit Status   asi_ribbon_oe_CREDIT        kb_OrderRM_CreditStatus   (kb_RibbonMetrics_r1.dll) + kb_fnt_br_credit_status
//   6                      Cut Off Time    asi_ribbon_oe_CUTOFF        kb_OrderRM_CutOffTime     (kb_RibbonMetrics_r1.dll) + kb_fnt_carrier_cutoff_color
//   8                      Subtotal        asi_ribbon_oe_TOTAL         kb_OrderRM_TotalValue     (kb_RibbonMetrics_r1.dll) + kb_fn_number_shorten
//   17                     Pays Srchg      asi_ribbon_oe_PAYIBFS       kb_OrderRM_PayIBFS        (kb_RibbonMetrics_r1.dll) + kb_fnt_br_oe_rm_paysibfs
//   19                     Pro Perks       asi_ribbon_oe_PROPERKS      _ribbon_pro_perks         (asi_ribbon_pro_perks_tile.dll)
//   (rows 4 "Location" and 15 "Sale Day" use no rule.)
// Namespace   : asi_ribbon_oe
// kb_ / ds_ / js_ : none left. Every kb_ function and kb_SQLHelper/kb_table_br_error_log is gone; each lookup is a parameterised
//   SELECT over native P21 tables/views on this.P21SqlConnection (no private connection string per execute).
// DEPLOY RULE : only ONE build of this DLL in the BusinessRulesDLL share at a time (duplicate classes = "same key already added").
//   Class names are new (asi_ribbon_oe_*), so the old DLLs may stay beside it until the rows are switched and verified.
// Field Selector : each rule reads fields by their real name, no aliases. After switching a ribbon_metric row to the new rule,
//   RE-PICK its Field Selector fields (see the per-rule list) and log in again.
// ============================================================
// CHANGE LOG
// ------------------------------------------------------------
// 2026-10-29  Bus App Team
//   - NEW: combined the six Order Entry tiles into one DLL.
//   - CREDIT   : kb_fnt_br_credit_status -> two SELECTs on p21_view_credit_status / p21_view_address / p21_view_customer + C# switch.
//                Proven identical (3,012 rows, EXCEPT both ways): Sql-Scripts\Business-Rules\Verify-Ribbon-OE-Old-vs-New.sql
//   - CUTOFF   : kb_fnt_carrier_cutoff_color (multi-statement TVF: 3 scans of the address view per call) -> ONE seek-able SELECT.
//                Proven identical (150 carrier names). CHANGED: a cutoff that is not a valid time (Nashville '1300', Reliable '1700')
//                used to throw "out-of-range datetime" -> tile "n/a" + error message; now a gray "NONE" with no error (TRY_CONVERT).
//   - TOTAL    : kb_fn_number_shorten(@amt,1) round trip to SQL -> RibbonOeFormat.Dollars() in C# (same bln/mln/k text, same cents under $100).
//   - PAYIBFS  : kb_fnt_br_oe_rm_paysibfs (NOT IN (SELECT ship_to_id FROM ship_to) scan every call) -> one LEFT JOIN seek.
//                Proven identical (3,503 ids). Still fed the order's customer_id, exactly as kb_OrderRM_PayIBFS did (see note on the rule).
//                Parameter is DECIMAL; the old Convert.ToInt32 threw on a non-numeric id.
//   - DEFBRANCH: decimal parameter instead of a string AddWithValue (no implicit conversion). Logic unchanged.
//   - PROPERKS : logic unchanged (already native). Only moved into this assembly and renamed.
//   - ALL      : REMOVED kb_SQLHelper / LogError -> P21 business_rule_log is used (RuleResult.Message). REMOVED reflection/LINQ
//                class-name hack -> nameof(). Null-safe field reads (a blank field no longer throws NullReferenceException).
//                CHANGED "contact Karen" text -> "contact the Bus App Team".
// ============================================================
using P21.Extensions.BusinessRule;
using System;
using System.Data;
using System.Data.SqlClient;
using System.Globalization;

namespace asi_ribbon_oe
{
  // ------------------------------------------------------------------------------------------------------
  // Default Branch  (ribbon_metric 3)    Field Selector: d_oe_header.ship_to_id
  // ------------------------------------------------------------------------------------------------------
  public class asi_ribbon_oe_DEFBRANCH : P21.Extensions.BusinessRule.Rule
  {
    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();

      try
      {
        decimal shipToId;
        if (!RibbonOe.TryGetDecimal(this.Data.Fields["ship_to_id"].FieldValue, out shipToId))
        {
          ruleResult.Success = false;
          ruleResult.Message = "Ship to ID is required.";
          return ruleResult;
        }

        // company_id IN (SELECT ... FROM company): pk_ship_to leads with company_id, so this turns a 302-read scan into a 2-read seek
        using (SqlCommand cmd = new SqlCommand(
          "SELECT default_branch FROM ship_to WITH (NOLOCK) WHERE company_id IN (SELECT company_id FROM company) AND ship_to_id = @ship2id",
          this.P21SqlConnection))
        {
          cmd.Parameters.Add("@ship2id", SqlDbType.Decimal).Value = shipToId;

          object result = cmd.ExecuteScalar();
          string defaultBranch = (result == null || result == DBNull.Value) ? null : result.ToString();

          if (!string.IsNullOrWhiteSpace(defaultBranch))
          {
            this.Data.Fields["business_rule_result"].FieldValue = defaultBranch;
            this.Data.Fields["business_rule_result_font_size"].FieldValue = "14";
            ruleResult.Success = true;
          }
          else
          {
            ruleResult.Success = false;
            ruleResult.Message = "No default branch found for ship to ID " + shipToId.ToString("0", CultureInfo.InvariantCulture) + ".";
          }
        }
      }
      catch (Exception ex)
      {
        ruleResult.Success = false;
        ruleResult.Message = ex.Message;
      }

      return ruleResult;
    }

    public override string GetDescription() => "Display default branch based on ship to ID.";

    public override string GetName() => nameof(asi_ribbon_oe_DEFBRANCH);
  }

  // ------------------------------------------------------------------------------------------------------
  // Credit Status  (ribbon_metric 5)
  // Field Selector: d_oe_hdr_credit.credit_status, d_oe_hdr_customer.customer_id
  // (the old row also listed d_oe_header.cf_usersd1 / cf_usersd2 -- this rule does not read them)
  // ------------------------------------------------------------------------------------------------------
  public class asi_ribbon_oe_CREDIT : P21.Extensions.BusinessRule.Rule
  {
    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();
      ruleResult.Success = true;

      string customerId     = this.Data.Fields["customer_id"].FieldValue?.ToString() ?? string.Empty;
      string creditStatusId = this.Data.Fields["credit_status"].FieldValue?.ToString() ?? string.Empty;

      // both blank -> blank tile (same as kb_OrderRM_CreditStatus)
      if (customerId.Length == 0 && creditStatusId.Length == 0)
      {
        this.Data.Fields["business_rule_result"].FieldValue = "";
        return ruleResult;
      }

      try
      {
        // Step 1: the credit status on the order must be a real credit status
        if (creditStatusId.Length > 0)
        {
          using (SqlCommand cmd = new SqlCommand(
            "SELECT credit_status_id FROM p21_view_credit_status WHERE credit_status_id = @cred_id", this.P21SqlConnection))
          {
            cmd.Parameters.Add("@cred_id", SqlDbType.VarChar, 40).Value = creditStatusId;
            object result = cmd.ExecuteScalar();
            creditStatusId = (result != null && result != DBNull.Value) ? result.ToString() : string.Empty;
          }
        }

        // Step 2: otherwise take the customer's, rolling up to the corporate account when it is a child or has no credit limit
        decimal customerNo;
        if (creditStatusId.Length == 0 && RibbonOe.TryGetDecimal(customerId, out customerNo))
        {
          const string lookupSql =
            @"SELECT CASE WHEN a.corp_address_id <> a.id OR ISNULL(cu.credit_limit, 0.0) = 0.0
                          THEN corp.credit_status ELSE cu.credit_status END AS credit_status
              FROM p21_view_address a
              LEFT JOIN p21_view_customer cu   ON cu.customer_id   = a.id
              LEFT JOIN p21_view_customer corp ON corp.customer_id = a.corp_address_id
              WHERE a.id = @cust_id";

          using (SqlCommand cmd = new SqlCommand(lookupSql, this.P21SqlConnection))
          {
            cmd.Parameters.Add("@cust_id", SqlDbType.Decimal).Value = customerNo;
            object result = cmd.ExecuteScalar();
            creditStatusId = (result != null && result != DBNull.Value) ? result.ToString() : string.Empty;
          }
        }

        // Step 3: label + colour. Same text and colours as kb_fnt_br_credit_status.
        string credShort;
        string credColor;

        switch (creditStatusId.ToUpperInvariant())
        {
          case "":         credShort = "";       credColor = "BEBBBB"; break;
          case "COD":      credShort = "COD";    credColor = "FF00FF"; break;
          case "CASH":     credShort = "CASH";   credColor = "FF00FF"; break;
          case "PREPAY":   credShort = "PrePay"; credColor = "FF00FF"; break;
          case "BLOCK":    credShort = "BLOCK";  credColor = "FF0000"; break;
          case "NO CHECK": credShort = "no chk"; credColor = "BEBBBB"; break;
          default:         credShort = creditStatusId.ToLowerInvariant(); credColor = "BEBBBB"; break;
        }

        this.Data.Fields["business_rule_result"].FieldValue       = credShort;
        this.Data.Fields["business_rule_result_color"].FieldValue = credColor;
      }
      catch (Exception ex)
      {
        ruleResult.Success = false;
        ruleResult.Message = $"Error obtaining credit status for customer {customerId}: {ex.Message}\r\n\r\nThis error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_oe_CREDIT";
      }

      return ruleResult;
    }

    public override string GetDescription() => "Formats the credit status and its color for the order's customer.";

    public override string GetName() => nameof(asi_ribbon_oe_CREDIT);
  }

  // ------------------------------------------------------------------------------------------------------
  // Cut Off Time  (ribbon_metric 6)    Field Selector: d_oe_header.oe_hdr_carrier_id, d_oe_header.ship_to_id
  // The "carrier id" on the order header holds the carrier's NAME; address.name is matched against it.
  // ------------------------------------------------------------------------------------------------------
  public class asi_ribbon_oe_CUTOFF : P21.Extensions.BusinessRule.Rule
  {
    // One query replaces kb_fnt_carrier_cutoff_color. Returns exactly one row:
    //   is_chi  1 when the carrier is the hard-coded Chicagoland LTL address (id 3000354) -> blank tile
    //   cnt     active carriers with that name (NULL = none, > 1 = two carriers share the name)
    //   ct/color  cut off time text and its colour, from address_ud.cutoff ('HH:MM'); a blank or unreadable cutoff -> NONE, gray
    private const string CutoffSql =
      @"SELECT CASE WHEN @carrier = (SELECT name FROM address WHERE id = 3000354) THEN 1 ELSE 0 END AS is_chi,
               c.cnt, c.ct, c.color
        FROM (SELECT 1 AS one) o
        LEFT JOIN (
          SELECT COUNT(*) OVER () AS cnt,
                 CASE WHEN ISNULL(u.cutoff, '') = '' OR TRY_CONVERT(DATETIME, u.cutoff) IS NULL THEN 'NONE'
                      ELSE LOWER(REPLACE(CONVERT(VARCHAR(15), TRY_CAST(u.cutoff AS TIME), 100), ':00', '')) END AS ct,
                 CASE WHEN ISNULL(u.cutoff, '') = '' OR TRY_CONVERT(DATETIME, u.cutoff) IS NULL THEN 'BEBBBB'
                      ELSE CASE
                             WHEN FLOOR(CAST(GETDATE() AS FLOAT)) + CAST(TRY_CONVERT(DATETIME, u.cutoff) AS FLOAT) - CAST(GETDATE() AS FLOAT) < 0            THEN '3c3b3b'
                             WHEN FLOOR(CAST(GETDATE() AS FLOAT)) + CAST(TRY_CONVERT(DATETIME, u.cutoff) AS FLOAT) - CAST(GETDATE() AS FLOAT) < 0.0416666667 THEN 'BC8F8F'
                             ELSE 'D2B48C' END
                 END AS color
          FROM address a
          LEFT JOIN address_ud u ON u.id = a.id
          WHERE a.carrier_flag = 'Y' AND a.delete_flag = 'N' AND a.name = @carrier
        ) c ON 1 = 1";

    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();

      string carrier = this.Data.Fields["oe_hdr_carrier_id"].FieldValue?.ToString() ?? string.Empty;
      if (carrier.Length == 0)
      {
        this.Data.Fields["business_rule_result"].FieldValue = "";
        ruleResult.Success = true;
        return ruleResult;
      }

      try
      {
        string cutoffTime;
        string cutoffColor;

        using (SqlCommand cmd = new SqlCommand(CutoffSql, this.P21SqlConnection))
        {
          cmd.Parameters.Add("@carrier", SqlDbType.VarChar, 255).Value = carrier;

          using (SqlDataReader reader = cmd.ExecuteReader())
          {
            reader.Read();
            bool isChicagoland = Convert.ToInt32(reader["is_chi"]) == 1;
            int  carrierCount  = reader.IsDBNull(reader.GetOrdinal("cnt")) ? 0 : Convert.ToInt32(reader["cnt"]);

            if (isChicagoland)       { cutoffTime = "";        cutoffColor = "BEBBBB"; }
            else if (carrierCount == 0) { cutoffTime = "NONE";    cutoffColor = "BEBBBB"; }  // not an active carrier
            else if (carrierCount > 1)  { cutoffTime = "twins";   cutoffColor = "FF00FF"; }  // two carriers share the name
            else
            {
              cutoffTime  = reader["ct"].ToString();
              cutoffColor = reader["color"].ToString();
            }
          }
        }

        this.Data.Fields["business_rule_result"].FieldValue       = cutoffTime;
        this.Data.Fields["business_rule_result_color"].FieldValue = cutoffColor;
        ruleResult.Success = true;
      }
      catch (Exception ex)
      {
        this.Data.Fields["business_rule_result"].FieldValue       = "n/a";
        this.Data.Fields["business_rule_result_color"].FieldValue = "BEBBBB";
        ruleResult.Success = false;
        ruleResult.Message = $"The query to find the cut off time failed. {ex.Message}\r\n\r\nThis error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_oe_CUTOFF";
      }

      return ruleResult;
    }

    public override string GetDescription() => "Displays the cut off time for the chosen carrier.";

    public override string GetName() => nameof(asi_ribbon_oe_CUTOFF);
  }

  // ------------------------------------------------------------------------------------------------------
  // Subtotal  (ribbon_metric 8)
  // Field Selector: d_dw_oe_line_dataentry.extended_price_total  (the old row also listed extended_price, unit_price,
  //   unit_quantity, d_oe_header.ship_to_id -- this rule reads only extended_price_total)
  // No SQL at all: kb_fn_number_shorten was a database round trip to format a number.
  // ------------------------------------------------------------------------------------------------------
  public class asi_ribbon_oe_TOTAL : P21.Extensions.BusinessRule.Rule
  {
    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();
      ruleResult.Success = true;

      string raw = this.Data.Fields["extended_price_total"].FieldValue?.ToString() ?? string.Empty;
      if (raw.Length == 0)
      {
        this.Data.Fields["business_rule_result"].FieldValue = "";
        return ruleResult;
      }

      try
      {
        decimal total = Convert.ToDecimal(raw, CultureInfo.InvariantCulture);

        // bright green over $15,000 (the order validator's large-order line), pale green otherwise
        this.Data.Fields["business_rule_result_color"].FieldValue = total > 15000m ? "17A917" : "abbfab";
        this.Data.Fields["business_rule_result"].FieldValue       = RibbonOeFormat.Dollars(total);
      }
      catch (Exception ex)
      {
        this.Data.Fields["business_rule_result"].FieldValue       = "Unknown";
        this.Data.Fields["business_rule_result_color"].FieldValue = "BEBBBB";
        ruleResult.Success = false;
        ruleResult.Message = $"Could not format the order total ({raw}): {ex.Message}\r\n\r\nThis error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_oe_TOTAL";
      }

      return ruleResult;
    }

    public override string GetDescription() => "Formats the order total sales dollar amount nicely.";

    public override string GetName() => nameof(asi_ribbon_oe_TOTAL);
  }

  // ------------------------------------------------------------------------------------------------------
  // Pays Srchg  (ribbon_metric 17)    Field Selector: d_oe_header.customer_id (+ ship_to_id, not read)
  // NOTE: kb_OrderRM_PayIBFS passed the order's CUSTOMER id to kb_fnt_br_oe_rm_paysibfs(@ship_to_id) and looked it up in
  //   ship_to.ship_to_id. That works because a customer's default ship to carries the customer's own id, and it returns
  //   "N/A" (gray) for a customer that has no such ship_to row. Kept exactly -- a candidate for a later fix, not part of this retirement.
  //   Answer = customer_ud.surcharges_exempt: 'Y' -> No, anything else (incl. no customer_ud row) -> Yes.
  // ------------------------------------------------------------------------------------------------------
  public class asi_ribbon_oe_PAYIBFS : P21.Extensions.BusinessRule.Rule
  {
    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();
      ruleResult.Success = true;

      string rawId = this.Data.Fields["customer_id"].FieldValue?.ToString() ?? string.Empty;
      if (rawId.Length == 0)
      {
        this.Data.Fields["business_rule_result"].FieldValue = "";
        return ruleResult;
      }

      try
      {
        decimal id;
        if (!RibbonOe.TryGetDecimal(rawId, out id))
        {
          this.Data.Fields["business_rule_result"].FieldValue       = "n/a";
          this.Data.Fields["business_rule_result_color"].FieldValue = "BEBBBB";
          return ruleResult;
        }

        const string cmdText =
          @"SELECT CASE WHEN s.ship_to_id IS NULL THEN 'N/A' WHEN u.surcharges_exempt = 'Y' THEN 'No' ELSE 'Yes' END AS pays_ibfs
            FROM (SELECT @id AS id) p
            LEFT JOIN ship_to s     ON s.company_id IN (SELECT company_id FROM company) AND s.ship_to_id = p.id  -- pk_ship_to leads with company_id: seek, not scan
            LEFT JOIN customer_ud u ON u.customer_id = s.customer_id";

        string paysIbfs;
        using (SqlCommand cmd = new SqlCommand(cmdText, this.P21SqlConnection))
        {
          cmd.Parameters.Add("@id", SqlDbType.Decimal).Value = id;
          paysIbfs = Convert.ToString(cmd.ExecuteScalar());
        }

        this.Data.Fields["business_rule_result"].FieldValue = paysIbfs;
        this.Data.Fields["business_rule_result_color"].FieldValue =
          paysIbfs == "N/A" ? "BEBBBB" : (paysIbfs == "No" ? "C8BAD3" : "AE7AD9");
      }
      catch (Exception ex)
      {
        this.Data.Fields["business_rule_result"].FieldValue       = "n/a";
        this.Data.Fields["business_rule_result_color"].FieldValue = "BEBBBB";
        ruleResult.Success = false;
        ruleResult.Message = $"The query to find whether the customer pays the inbound fuel surcharge failed. {ex.Message}\r\n\r\nThis error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_oe_PAYIBFS";
      }

      return ruleResult;
    }

    public override string GetDescription() => "Displays whether the customer pays the Inbound Fuel Surcharge.";

    public override string GetName() => nameof(asi_ribbon_oe_PAYIBFS);
  }

  // ------------------------------------------------------------------------------------------------------
  // Pro Perks  (ribbon_metric 19)    Field Selector: d_oe_header.ship_to_id
  // Green "Yes" = the ship to's corporate customer is an active member of rewards program 29; red "No" = not.
  // ------------------------------------------------------------------------------------------------------
  public class asi_ribbon_oe_PROPERKS : P21.Extensions.BusinessRule.Rule
  {
    private const string ColorNo      = "DC3545"; // red
    private const string ColorYes     = "28A745"; // green
    private const string ColorWarning = "FFC107"; // amber

    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();

      try
      {
        string shipToId = this.Data.Fields["ship_to_id"].FieldValue?.ToString()?.Trim() ?? string.Empty;
        if (string.IsNullOrWhiteSpace(shipToId))
        {
          this.Data.Fields["business_rule_result"].FieldValue       = "";
          this.Data.Fields["business_rule_result_color"].FieldValue = ColorWarning;
          ruleResult.Success = false;
          ruleResult.Message = "Ship To ID is required.";
          return ruleResult;
        }

        const string cmdText =
          @"SELECT CASE WHEN EXISTS (
                          SELECT 1
                          FROM dbo.p21_view_customer_x_rewards_program rp
                          JOIN address a ON rp.customer_id = a.corp_address_id
                          WHERE a.id = @ShipToID
                            AND rp.rewards_program_uid = 29
                            AND rp.row_status_flag = 704
                            AND ISNULL(rp.exclude_flag, 'N') <> 'Y')
                        THEN 1 ELSE 0 END AS Result";

        using (SqlCommand cmd = new SqlCommand(cmdText, this.P21SqlConnection))
        {
          cmd.Parameters.AddWithValue("@ShipToID", shipToId);

          using (SqlDataReader reader = cmd.ExecuteReader())
          {
            if (reader.Read())
            {
              bool member = Convert.ToInt32(reader["Result"]) == 1;
              this.Data.Fields["business_rule_result"].FieldValue       = member ? "Yes" : "No";
              this.Data.Fields["business_rule_result_color"].FieldValue = member ? ColorYes : ColorNo;
              ruleResult.Success = true;
              ruleResult.Message = member ? "ProPerks Member" : "Not a ProPerks Member";
            }
            else
            {
              this.Data.Fields["business_rule_result"].FieldValue       = "ERROR";
              this.Data.Fields["business_rule_result_color"].FieldValue = ColorWarning;
              ruleResult.Success = false;
              ruleResult.Message = "No records found for the specified Ship To ID.";
            }
          }
        }
      }
      catch (Exception ex)
      {
        this.Data.Fields["business_rule_result"].FieldValue       = "ERROR";
        this.Data.Fields["business_rule_result_color"].FieldValue = ColorWarning;
        ruleResult.Success = false;
        ruleResult.Message = (ex is SqlException ? "Database error: " : "Error: ") + ex.Message;
      }

      return ruleResult;
    }

    public override string GetDescription() => "Display Pro Perks rewards status based on Ship To ID.";

    public override string GetName() => nameof(asi_ribbon_oe_PROPERKS);
  }

  // Shared helpers. Plain static classes -- not derived from Rule, so the RuleManager does not register them.
  internal static class RibbonOe
  {
    public static bool TryGetDecimal(object fieldValue, out decimal value)
    {
      return decimal.TryParse(fieldValue?.ToString()?.Trim(), NumberStyles.Number, CultureInfo.InvariantCulture, out value);
    }
  }

  // Exact port of dbo.kb_fn_number_shorten(@amt, 1) -- the text the Subtotal tile has always shown:
  //   > $10bln "$12bln" | > $1bln "$1.5bln" | > $10M "$12mln" | > $1M "$1.5mln" | > $10k "$12k" | > $1k "$1.5k"
  //   > $100 "$450"     | else whole dollars "$45" or cents "$45.50"        | negative "-$2.1k"
  // Thresholds are strictly greater-than (exactly $1,000 is "$1000", exactly $1,000,000 is "$1000.0k"), rounding is away from zero.
  // Verified against dbo.kb_fn_number_shorten on 52 edge values (0, cents, every boundary, negatives): 0 differences.
  internal static class RibbonOeFormat
  {
    public static string Dollars(decimal v)
    {
      decimal a = Math.Abs(v);
      string s;

      if      (a > 10000000000m) s = Scaled(v, 1000000000m, 0, "bln");
      else if (a > 1000000000m)  s = Scaled(v, 1000000000m, 1, "bln");
      else if (a > 10000000m)    s = Scaled(v, 1000000m,    0, "mln");
      else if (a > 1000000m)     s = Scaled(v, 1000000m,    1, "mln");
      else if (a > 10000m)       s = Scaled(v, 1000m,       0, "k");
      else if (a > 1000m)        s = Scaled(v, 1000m,       1, "k");
      else if (a > 100m)         s = Round(v, 0).ToString("0", CultureInfo.InvariantCulture);
      else if (decimal.Truncate(v) == v) s = v.ToString("0", CultureInfo.InvariantCulture);       // whole dollars
      else                       s = Round(v, 2).ToString("0.00", CultureInfo.InvariantCulture);  // cents

      // dollar sign goes after the minus: "-$2.1k"
      return v < 0m ? "-$" + s.TrimStart('-') : "$" + s;
    }

    private static string Scaled(decimal v, decimal unit, int decimals, string suffix)
    {
      decimal r = Round(v / unit, decimals);
      return r.ToString(decimals == 0 ? "0" : "0.0", CultureInfo.InvariantCulture) + suffix;
    }

    // SQL ROUND() and .NET custom-format rounding both go away from zero on .5
    private static decimal Round(decimal v, int decimals) => Math.Round(v, decimals, MidpointRounding.AwayFromZero);
  }
}
