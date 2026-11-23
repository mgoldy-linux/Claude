<#
  Build-LowMargin-Daily-Review.ps1

  SAMPLE of the daily Low Margin review workbook Alex Sivongsay asked for (email 2026-11-20), in place of
  the automatic alert emails. READ-ONLY against the data warehouse (asdwdb01.ahi.local / P21), which is a
  nightly (~2:05 AM) restore of Prod - so the file is current through LAST NIGHT, not same-day.

  It re-applies the live alerts' rules (104/105 main pair, 106/107 PAD pair) to orders CREATED in the window,
  using today's inv_loc costs. Because it runs on the next morning's data it can differ from what the alerts
  said at order entry: an order edited after it was entered, or a cost changed since, can move in or out.

  Nothing is created in the warehouse. SQL lives next to this file (LowMargin-Daily-Review.sql, tokens {{FROM}} / {{TO}}).
  Excel header rows: bold + colour fill, frozen, filtered. No -TableStyle (it crashes ImportExcel 7.8.10 here).
#>
param(
    [datetime]$From = '2026-11-16',
    [datetime]$To   = '2026-11-23',                       # exclusive
    [string]$OutFile = 'C:\Claude\Reports\Low-Margin-Daily-Review-SAMPLE.xlsx',
    # URL that opens an order in P21 Web, with {ORDER} where the order number goes. Blank = no hyperlinks.
    # No deep-link format is documented or recorded here yet - copy the address-bar URL of an order opened in
    # P21 Web and replace its order number with {ORDER}. Prod web host: p21web.allsurfaces.com (port 3443).
    [string]$OrderLinkTemplate = ''
)

$ErrorActionPreference = 'Stop'
Import-Module dbatools, ImportExcel
Set-DbatoolsConfig -FullName sql.connection.trustcert -Value $true
Set-DbatoolsConfig -FullName sql.connection.encrypt   -Value $false

$sql = (Get-Content (Join-Path $PSScriptRoot 'LowMargin-Daily-Review.sql') -Raw).
        Replace('{{FROM}}', $From.ToString('yyyy-MM-dd')).Replace('{{TO}}', $To.ToString('yyyy-MM-dd'))

$lines = @(Invoke-DbaQuery -SqlInstance 'asdwdb01.ahi.local' -Database 'P21' -Query $sql -EnableException -QueryTimeout 300 -As PSObject)
$newest = (Invoke-DbaQuery -SqlInstance 'asdwdb01.ahi.local' -Database 'P21' -As PSObject -Query 'SELECT MAX(date_created) AS d FROM dbo.oe_hdr').d
Write-Host ("lines: {0}, orders: {1}" -f $lines.Count, (@($lines | Select-Object -ExpandProperty order_no -Unique)).Count)

function Get-AlertText($rows) {
    $t = @()
    if ($rows.a104_team       -contains 'Y') { $t += 'Team' }
    if ($rows.a105_purchasing -contains 'Y') { $t += 'Purchasing (vs MAC)' }
    if ($rows.a106_pad_team   -contains 'Y') { $t += 'PAD Team' }
    if ($rows.a107_pad_purch  -contains 'Y') { $t += 'PAD Purchasing' }
    $t -join ' + '
}

# Sales rep: the ASI commission table (customer + item commission class) when it names a rep with a usable mailbox,
# otherwise the order's primary sales rep from P21 - the same fallback rule proposed for the live alerts.
function Get-RepChoice($l) {
    if ($l.commclass_rep -and $l.commclass_rep_has_email -eq 'Y') { [pscustomobject]@{ Name = $l.commclass_rep; Source = 'Commission table' } }
    else { [pscustomobject]@{ Name = $l.primary_rep; Source = 'Primary rep (no commission-table rep)' } }
}

# ---------------- tab 1: one row per order ----------------
$orders = foreach ($g in ($lines | Group-Object order_no)) {
    $r = @($g.Group); $f = $r[0]
    $picked = @($r | ForEach-Object { Get-RepChoice $_ })
    $names  = @($picked | ForEach-Object { $_.Name } | Where-Object { $_ } | Select-Object -Unique)
    $srcs   = @($picked | ForEach-Object { $_.Source } | Select-Object -Unique)
    [pscustomobject][ordered]@{
        'Alert date'               = [datetime]$f.alert_date
        'Order #'                  = [int]$f.order_no
        'Customer #'               = $f.customer_id
        'Customer'                 = $f.customer_name
        'Location #'               = $f.location_id
        'Location'                 = $f.location_name
        'Order taker'              = $f.order_taker
        'Job'                      = $f.job_name
        'Order total'              = [decimal]$f.order_total
        'Alerting lines'           = $r.Count
        'Lowest GM % off MAC'      = [decimal](($r | Measure-Object pct_off_mac -Minimum).Minimum)
        'Lowest GM % off Std'      = [decimal](($r | Measure-Object pct_off_std -Minimum).Minimum)
        'Alerts that fire'         = Get-AlertText $r
        'Std cost > supplier cost' = $(if ($r.std_gt_supplier -contains 'Y') { 'Y' } else { 'N' })
        'Sales rep'                = ($names -join '; ')
        'Rep source'               = $(if ($srcs.Count -gt 1) { 'Mixed' } else { $srcs[0] })
        'Follow-up needed? (Y/N)'  = ''
        'Who was notified'         = ''
        'Notes'                    = ''
    }
}
$orders = @($orders | Sort-Object 'Alert date', 'Order #')

# ---------------- tab 2: one row per alerting line ----------------
$detail = foreach ($l in $lines) {
    [pscustomobject][ordered]@{
        'Alert date'               = [datetime]$l.alert_date
        'Order #'                  = [int]$l.order_no
        'Line #'                   = $l.line_no
        'Customer #'               = $l.customer_id
        'Customer'                 = $l.customer_name
        'Location #'               = $l.location_id
        'Order taker'              = $l.order_taker
        'Item'                     = $l.item_id
        'Description'              = $l.item_description
        'Product group'            = $l.product_group
        'Order qty'                = [decimal]$l.order_qty
        'UOM'                      = $l.uom
        'Sell price'               = [decimal]$l.sell_price
        'MAC'                      = [decimal]$l.unit_mac
        'Standard cost'            = [decimal]$l.unit_std_cost
        'Supplier cost'            = [decimal]$l.unit_supplier
        'GM % off MAC'             = [decimal]$l.pct_off_mac
        'GM % off Std'             = [decimal]$l.pct_off_std
        'Line sales amount'        = [decimal]$l.line_extended
        'Order total'              = [decimal]$l.order_total
        'Price overridden'         = $l.price_overridden
        'Team'                     = $l.a104_team
        'Purchasing (vs MAC)'      = $l.a105_purchasing
        'PAD Team'                 = $l.a106_pad_team
        'PAD Purchasing'           = $l.a107_pad_purch
        'Std cost > supplier cost' = $l.std_gt_supplier
        'Sales rep'                = (Get-RepChoice $l).Name
        'Rep source'               = (Get-RepChoice $l).Source
    }
}

# ---------------- tab 3: summary by day ----------------
$summary = foreach ($d in ($lines | Group-Object alert_date | Sort-Object { [datetime]$_.Name })) {
    $r = @($d.Group)
    $cnt = { param($col) @($r | Where-Object { $_.$col -eq 'Y' } | Select-Object -ExpandProperty order_no -Unique).Count }
    [pscustomobject][ordered]@{
        'Alert date'          = [datetime]$d.Name
        'Orders'              = @($r | Select-Object -ExpandProperty order_no -Unique).Count
        'Alerting lines'      = $r.Count
        'Team'                = & $cnt 'a104_team'
        'Purchasing (vs MAC)' = & $cnt 'a105_purchasing'
        'PAD Team'            = & $cnt 'a106_pad_team'
        'PAD Purchasing'      = & $cnt 'a107_pad_purch'
    }
}
$summary = @($summary)
$summary += [pscustomobject][ordered]@{
    'Alert date'          = 'Total'
    'Orders'              = ($summary | Measure-Object Orders -Sum).Sum
    'Alerting lines'      = ($summary | Measure-Object 'Alerting lines' -Sum).Sum
    'Team'                = ($summary | Measure-Object Team -Sum).Sum
    'Purchasing (vs MAC)' = ($summary | Measure-Object 'Purchasing (vs MAC)' -Sum).Sum
    'PAD Team'            = ($summary | Measure-Object 'PAD Team' -Sum).Sum
    'PAD Purchasing'      = ($summary | Measure-Object 'PAD Purchasing' -Sum).Sum
}

# ---------------- tab 4: about ----------------
$about = @(
    'SAMPLE - Low Margin daily review (built for Alex Sivongsay, request of 2026-11-20)'
    ''
    ('Period: orders created {0:MM/dd/yyyy} through {1:MM/dd/yyyy}.' -f $From, $To.AddDays(-1))
    ('Data: the data warehouse, a nightly restore of Prod. Newest order in it: {0:MM/dd/yyyy hh:mm tt}. Today''s orders appear tomorrow morning.' -f $newest)
    ''
    'ORDERS TO REVIEW  - one row per order. The four right-hand columns are blank for the team to fill in.'
    'ALERT LINES       - one row per order line that met an alert rule. Team / Purchasing / PAD columns show which alert would have fired.'
    'SUMMARY           - orders per day and per alert.'
    ''
    'RULES (same as the live alerts): order total over $1,000; line extended standard cost over $500; margin under 5% off MAC or Standard cost (Team),'
    'under 5% off MAC (Purchasing); PAD items under -5% (PAD alerts). Excludes OCHARGE, SAMPLES and SURFACE items, ESTORE takers, closeout / E&O jobs,'
    'RMAs and the same excluded customers as the alerts.'
    ''
    'WHY IT CAN DIFFER FROM THE EMAILS: the alerts judge an order the moment it is entered; this file judges it as it stands this morning, using today''s costs.'
    'An order edited after entry, or an item whose cost changed, can move in or out. Orders shown here that never got an email may also be alerts that were not delivered.'
    ''
    'SALES REP: taken from the ASI commission table (the rep kept by customer and item commission class). When the table has no rep for that customer and class,'
    'or that rep has no usable mailbox, the order''s primary sales rep from P21 is shown instead. "Rep source" says which one was used.'
)

# ---------------- write the workbook ----------------
$dir = Split-Path $OutFile
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
if (Test-Path $OutFile) { Remove-Item $OutFile -Force }

$orders  | Export-Excel -Path $OutFile -WorksheetName 'Orders to review' -AutoSize -FreezeTopRow -AutoFilter -BoldTopRow
$detail  | Export-Excel -Path $OutFile -WorksheetName 'Alert lines'      -AutoSize -FreezeTopRow -AutoFilter -BoldTopRow
$summary | Export-Excel -Path $OutFile -WorksheetName 'Summary'          -AutoSize -FreezeTopRow -BoldTopRow
$about   | ForEach-Object { [pscustomobject]@{ 'About this file' = $_ } } | Export-Excel -Path $OutFile -WorksheetName 'About' -AutoSize -BoldTopRow

$pkg = Open-ExcelPackage -Path $OutFile
function Format-Header($ws, $color, $fontColor) {
    $last = $ws.Dimension.End.Column
    $rng = $ws.Cells[1, 1, 1, $last]
    $rng.Style.Font.Bold = $true
    $rng.Style.Fill.PatternType = [OfficeOpenXml.Style.ExcelFillStyle]::Solid
    $rng.Style.Fill.BackgroundColor.SetColor($color)
    $rng.Style.Font.Color.SetColor($fontColor)
    $rng.Style.WrapText = $true
}
function Set-Fmt($ws, $header, $fmt) {
    $last = $ws.Dimension.End.Column
    for ($c = 1; $c -le $last; $c++) {
        if ($ws.Cells[1, $c].Text -eq $header) { $ws.Cells[2, $c, $ws.Dimension.End.Row, $c].Style.Numberformat.Format = $fmt }
    }
}
$white = [System.Drawing.Color]::White
Format-Header $pkg.Workbook.Worksheets['Orders to review'] ([System.Drawing.Color]::FromArgb(0, 95, 115))   $white
Format-Header $pkg.Workbook.Worksheets['Alert lines']      ([System.Drawing.Color]::FromArgb(94, 53, 177))  $white
Format-Header $pkg.Workbook.Worksheets['Summary']          ([System.Drawing.Color]::FromArgb(191, 54, 12))  $white
Format-Header $pkg.Workbook.Worksheets['About']            ([System.Drawing.Color]::FromArgb(56, 102, 65))  $white

$wsO = $pkg.Workbook.Worksheets['Orders to review']
$wsL = $pkg.Workbook.Worksheets['Alert lines']
$wsS = $pkg.Workbook.Worksheets['Summary']
foreach ($ws in $wsO, $wsL, $wsS) { Set-Fmt $ws 'Alert date' 'mm/dd/yyyy' }
Set-Fmt $wsO 'Order total' '$#,##0.00'
Set-Fmt $wsO 'Lowest GM % off MAC' '0.00'
Set-Fmt $wsO 'Lowest GM % off Std' '0.00'
foreach ($h in 'Sell price','MAC','Standard cost','Supplier cost','Line sales amount','Order total') { Set-Fmt $wsL $h '$#,##0.00' }
foreach ($h in 'GM % off MAC','GM % off Std') { Set-Fmt $wsL $h '0.00' }
Set-Fmt $wsL 'Order qty' '#,##0.##'
# the 4 review columns on the orders tab: light yellow so they read as "fill me in"
$ws = $wsO; $last = $ws.Dimension.End.Column
for ($c = 1; $c -le $last; $c++) {
    if ($ws.Cells[1, $c].Text -in 'Follow-up needed? (Y/N)', 'Who was notified', 'Notes') {
        $r = $ws.Cells[2, $c, [Math]::Max(2, $ws.Dimension.End.Row), $c]
        $r.Style.Fill.PatternType = [OfficeOpenXml.Style.ExcelFillStyle]::Solid
        $r.Style.Fill.BackgroundColor.SetColor([System.Drawing.Color]::FromArgb(255, 249, 196))
    }
}
$pkg.Workbook.Worksheets['About'].Column(1).Width = 150

# order number -> P21 Web hyperlink (only when a link template was supplied)
if ($OrderLinkTemplate) {
    if ($OrderLinkTemplate -notmatch '\{ORDER\}') { throw "OrderLinkTemplate must contain {ORDER}" }
    foreach ($ws in $wsO, $wsL) {
        $col = 0
        for ($c = 1; $c -le $ws.Dimension.End.Column; $c++) { if ($ws.Cells[1, $c].Text -eq 'Order #') { $col = $c; break } }
        if ($col -eq 0) { continue }
        for ($row = 2; $row -le $ws.Dimension.End.Row; $row++) {
            $cell = $ws.Cells[$row, $col]
            $ord = [string][int64]$cell.Value
            $cell.Hyperlink = [Uri]($OrderLinkTemplate.Replace('{ORDER}', $ord))
            $cell.Style.Font.UnderLine = $true
            $cell.Style.Font.Color.SetColor([System.Drawing.Color]::FromArgb(5, 99, 193))
        }
    }
}
Close-ExcelPackage $pkg
Write-Host "Wrote $OutFile"
