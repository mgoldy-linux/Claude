<#
  Export-Prod-LowMargin-State.ps1     READ-ONLY against Prod.  Run it yourself in PowerShell.

  Why: the Prod twins of scripts 16-20 must be built from Prod's OWN live view definition,
  not copied from Play (Play carries script 06's hardening, Prod does not -- same rule as
  script 11-PROD). This dumps what I need to build and diff them. Nothing is written to Prod.

  Output folder (created if missing): C:\Claude\Alerts\Low-Margin-Alert\prod-export-<yyyy-MM-dd>\
    p21_view_alert_oe_OrderEntry-PROD-LIVE.sql   exact OBJECT_DEFINITION of the view
    alerts-104-110.txt                           alerts 104-107 and any 110: status, where_clause, message uids
    tokens.txt                                   the three #3 tokens if present, plus current max token_uid
    sequences.txt                                current_value of the sequences the new scripts draw from
#>
Import-Module dbatools -ErrorAction Stop
Set-DbatoolsConfig -FullName sql.connection.trustcert -Value $true
Set-DbatoolsConfig -FullName sql.connection.encrypt   -Value $false

$inst = 'P21.allsurfaces.com'
$db   = 'P21'
$out  = Join-Path 'C:\Claude\Alerts\Low-Margin-Alert' ("prod-export-" + (Get-Date -Format 'yyyy-MM-dd'))
New-Item -ItemType Directory -Force $out | Out-Null

$who = Invoke-DbaQuery -SqlInstance $inst -Database $db -Query "SELECT @@SERVERNAME s, DB_NAME() d" -As PSObject
if ($who.s -ne 'ASP21DB1' -or $who.d -ne 'P21') { throw "Not Prod ($($who.s)/$($who.d)) - stopping." }

# 1) the live view text, verbatim
$def = Invoke-DbaQuery -SqlInstance $inst -Database $db -As SingleValue `
  -Query "SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.p21_view_alert_oe_OrderEntry'))"
[IO.File]::WriteAllText((Join-Path $out 'p21_view_alert_oe_OrderEntry-PROD-LIVE.sql'), $def, (New-Object Text.UTF8Encoding $false))

# 2) alerts
Invoke-DbaQuery -SqlInstance $inst -Database $db -As PSObject -Query @"
SELECT ai.alert_implementation_uid, ai.alert_implementation_name, ai.row_status_flag,
       ai.next_execution_start_point, ai.last_maintained_by,
       where_clause = CAST(ai.where_clause AS varchar(max)),
       message_uid = am.alert_message_uid
FROM   dbo.alert_implementation ai
LEFT JOIN dbo.alert_message am ON am.alert_implementation_uid = ai.alert_implementation_uid
WHERE  ai.alert_implementation_uid IN (104,105,106,107,110)
   OR  ai.alert_implementation_name LIKE '%Pricing Review%'
ORDER BY ai.alert_implementation_uid
"@ | Format-List | Out-String -Width 4000 | Set-Content (Join-Path $out 'alerts-104-110.txt')

# 3) tokens
Invoke-DbaQuery -SqlInstance $inst -Database $db -As PSObject -Query @"
SELECT t.token_uid, t.name, t.data_type_cd, t.available_areas
FROM   dbo.token t
WHERE  t.name IN ('unit_supplier_cost','std_cost_exceeds_supplier_cost','route_pricing_only')
UNION ALL
SELECT MAX(token_uid), '<max token_uid>', NULL, NULL FROM dbo.token
"@ | Format-Table -AutoSize | Out-String -Width 400 | Set-Content (Join-Path $out 'tokens.txt')

# 4) sequences (read-only; never NEXT VALUE FOR)
Invoke-DbaQuery -SqlInstance $inst -Database $db -As PSObject -Query @"
SELECT s.name, current_value = CAST(s.current_value AS bigint)
FROM   sys.sequences s
WHERE  s.name IN ('seq_token','seq_alert_type_x_token','seq_alert_implementation','seq_alert_message',
                  'seq_alert_recipient','seq_alert_implementation_query')
"@ | Format-Table -AutoSize | Out-String -Width 400 | Set-Content (Join-Path $out 'sequences.txt')

"Done -> $out"
Get-ChildItem $out | Select-Object Name, Length
