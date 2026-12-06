<#
.SYNOPSIS  Generates the animated "Quest map" contribution SVG from real GitHub contribution data.
.EXAMPLE   pwsh ./scripts/generate-contributions.ps1 -Login BloodSkyVenerable -OutFile assets/contributions.svg
           (needs env GITHUB_TOKEN; in GitHub Actions use secrets.GITHUB_TOKEN)
.EXAMPLE   ./scripts/generate-contributions.ps1 -DataFile sample.json -OutFile out.svg   (offline test)
NOTE: keep this file ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI).
#>
param(
    [string]$Login = 'BloodSkyVenerable',
    [string]$OutFile = 'assets/contributions.svg',
    [string]$DataFile = ''
)
$ErrorActionPreference = 'Stop'
$XP_PER_CONTRIBUTION = 10

function Get-DateStr($v) {
    if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    return [string]$v
}

# ---------- get data ----------
if ($DataFile) {
    $json = Get-Content $DataFile -Raw -Encoding UTF8 | ConvertFrom-Json
} else {
    if (-not $env:GITHUB_TOKEN) { throw 'GITHUB_TOKEN is not set.' }
    $query = 'query($login:String!){ user(login:$login){ contributionsCollection{ contributionCalendar{ totalContributions weeks{ contributionDays{ date contributionCount weekday } } } } } }'
    $body = @{ query = $query; variables = @{ login = $Login } } | ConvertTo-Json -Depth 6
    $json = Invoke-RestMethod -Uri 'https://api.github.com/graphql' -Method Post -Body $body -ContentType 'application/json' -Headers @{ Authorization = "bearer $($env:GITHUB_TOKEN)"; 'User-Agent' = 'quest-map-generator' }
    if ($json.errors) { throw ($json.errors | ConvertTo-Json -Depth 5) }
}
$cal = $json.data.user.contributionsCollection.contributionCalendar
$weeks = @($cal.weeks)
$total = [int]$cal.totalContributions

# ---------- stats ----------
$days = @()
foreach ($w in $weeks) {
    foreach ($d in @($w.contributionDays)) {
        $days += [pscustomobject]@{
            date              = (Get-DateStr $d.date)
            contributionCount = [int]$d.contributionCount
            weekday           = [int]$d.weekday
        }
    }
}
$days = @($days | Sort-Object { $_.date })
$max = 0
foreach ($d in $days) { if ([int]$d.contributionCount -gt $max) { $max = [int]$d.contributionCount } }
$best = 0; $run = 0
foreach ($d in $days) { if ([int]$d.contributionCount -gt 0) { $run++; if ($run -gt $best) { $best = $run } } else { $run = 0 } }
$current = 0
for ($i = $days.Count - 1; $i -ge 0; $i--) {
    if ([int]$days[$i].contributionCount -gt 0) { $current++ }
    elseif ($i -eq $days.Count - 1) { continue }   # today may still be empty
    else { break }
}
$xp = $total * $XP_PER_CONTRIBUTION

# ---------- drawing ----------
$mono = "'Courier New', Consolas, Menlo, monospace"
$W = 900; $H = 262; $gx = 60; $gy = 90; $step = 15
$ramp = @('#0f766e', '#14b8a6', '#2dd4bf', '#99f6e4')
$sb = New-Object System.Text.StringBuilder
[void]$sb.Append("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$W`" height=`"$H`" viewBox=`"0 0 $W $H`" font-family=`"$mono`" shape-rendering=`"crispEdges`">")
[void]$sb.Append("<rect width=`"$W`" height=`"$H`" fill=`"#ffd23f`"/><rect x=`"4`" y=`"4`" width=`"$($W - 8)`" height=`"$($H - 8)`" fill=`"#1b1035`"/>")
foreach ($st in @(@(120, 20, 3), @(330, 14, 2), @(560, 22, 3), @(700, 16, 2), @(840, 30, 3), @(250, 240, 2), @(610, 244, 2), @(790, 236, 3))) {
    [void]$sb.Append("<rect x=`"$($st[0])`" y=`"$($st[1])`" width=`"$($st[2])`" height=`"$($st[2])`" fill=`"#ffffff`" opacity=`"0.4`"/>")
}
[void]$sb.Append("<text x=`"30`" y=`"42`" font-size=`"20`" font-weight=`"bold`" fill=`"#ff3d7f`" transform=`"translate(2 2)`">CONTRIBUTION MAP</text>")
[void]$sb.Append("<text x=`"30`" y=`"42`" font-size=`"20`" font-weight=`"bold`" fill=`"#ffd23f`">CONTRIBUTION MAP</text>")
[void]$sb.Append("<text x=`"870`" y=`"42`" text-anchor=`"end`" font-size=`"13`" fill=`"#a78bfa`">$total CONTRIBUTIONS IN THE LAST YEAR</text>")
[void]$sb.Append("<text x=`"30`" y=`"64`" font-size=`"13`"><tspan fill=`"#2dd4bf`" font-weight=`"bold`">$xp XP</tspan><tspan fill=`"#a78bfa`">   |   STREAK </tspan><tspan fill=`"#ffd23f`" font-weight=`"bold`">$current</tspan><tspan fill=`"#a78bfa`">   |   BEST </tspan><tspan fill=`"#ff3d7f`" font-weight=`"bold`">$best</tspan></text>")

# month labels
$prevMonth = -1
for ($i = 0; $i -lt $weeks.Count; $i++) {
    $first = @($weeks[$i].contributionDays)[0]
    if (-not $first) { continue }
    $dt = [datetime]::Parse((Get-DateStr $first.date), [Globalization.CultureInfo]::InvariantCulture)
    if ($dt.Month -ne $prevMonth -and ($i -lt $weeks.Count - 2)) {
        [void]$sb.Append("<text x=`"$($gx + $i * $step)`" y=`"$($gy - 8)`" font-size=`"10`" fill=`"#a78bfa`">$($dt.ToString('MMM', [Globalization.CultureInfo]::InvariantCulture).ToUpper())</text>")
        $prevMonth = $dt.Month
    }
}
foreach ($dl in @(@(1, 'MON'), @(3, 'WED'), @(5, 'FRI'))) {
    [void]$sb.Append("<text x=`"30`" y=`"$($gy + $dl[0] * $step + 10)`" font-size=`"9`" fill=`"#a78bfa`">$($dl[1])</text>")
}

# cells
$activeCells = @()
for ($i = 0; $i -lt $weeks.Count; $i++) {
    foreach ($d in @($weeks[$i].contributionDays)) {
        $cnt = [int]$d.contributionCount
        $dStr = Get-DateStr $d.date
        $x = $gx + $i * $step; $y = $gy + [int]$d.weekday * $step
        if ($cnt -gt 0) {
            $ratio = $cnt / $max
            $lvl = 0; if ($ratio -gt 0.75) { $lvl = 3 } elseif ($ratio -gt 0.5) { $lvl = 2 } elseif ($ratio -gt 0.25) { $lvl = 1 }
            $col = $ramp[$lvl]
            $begin = [Math]::Round(($i % 8) * 0.17, 2)
            [void]$sb.Append("<rect x=`"$x`" y=`"$y`" width=`"12`" height=`"12`" fill=`"$col`"><animate attributeName=`"fill`" values=`"$col;#ffffff;$col`" dur=`"1.4s`" begin=`"${begin}s`" repeatCount=`"indefinite`"/><title>$($dStr): $cnt contributions</title></rect>")
            $activeCells += [pscustomobject]@{ x = $x; y = $y; date = $dStr; cnt = $cnt }
        } else {
            $delay = [Math]::Round($i * 0.05 + [int]$d.weekday * 0.04, 2)
            [void]$sb.Append("<rect x=`"$x`" y=`"$y`" width=`"12`" height=`"12`" fill=`"#3b2a66`"><animate attributeName=`"fill`" values=`"#3b2a66;#7c5ce0;#3b2a66`" dur=`"3.2s`" begin=`"${delay}s`" repeatCount=`"indefinite`"/></rect>")
        }
    }
}

# floating +XP for the latest active days (max 4)
$latest = @($activeCells | Sort-Object date -Descending | Select-Object -First 4)
$k = 0
foreach ($a in $latest) {
    $tx = [Math]::Max(34, [Math]::Min(866, $a.x + 6)); $ty = $a.y
    $b = [Math]::Round($k * 0.75, 2)
    [void]$sb.Append("<text x=`"$tx`" y=`"$ty`" text-anchor=`"middle`" font-size=`"11`" font-weight=`"bold`" fill=`"#ffd23f`" opacity=`"0`">+$($a.cnt * $XP_PER_CONTRIBUTION) XP<animate attributeName=`"y`" values=`"$ty;$($ty - 26)`" dur=`"3s`" begin=`"${b}s`" repeatCount=`"indefinite`"/><animate attributeName=`"opacity`" values=`"0;1;1;0`" keyTimes=`"0;0.15;0.7;1`" dur=`"3s`" begin=`"${b}s`" repeatCount=`"indefinite`"/></text>")
    $k++
}

# legend + footer
$ly = $gy + 7 * $step + 22
[void]$sb.Append("<text x=`"30`" y=`"$($ly + 10)`" font-size=`"10`" fill=`"#a78bfa`">$XP_PER_CONTRIBUTION XP PER CONTRIBUTION  |  UPDATED $((Get-Date).ToString('yyyy-MM-dd'))</text>")
[void]$sb.Append("<text x=`"690`" y=`"$($ly + 10)`" font-size=`"10`" fill=`"#a78bfa`">LESS</text>")
$lx = 722
foreach ($c in (@('#3b2a66') + $ramp)) { [void]$sb.Append("<rect x=`"$lx`" y=`"$ly`" width=`"12`" height=`"12`" fill=`"$c`"/>"); $lx += 15 }
[void]$sb.Append("<text x=`"$($lx + 4)`" y=`"$($ly + 10)`" font-size=`"10`" fill=`"#a78bfa`">MORE</text>")
[void]$sb.Append("</svg>")

$outFull = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $PWD.Path $OutFile }
$dir = Split-Path $outFull -Parent
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
[IO.File]::WriteAllText($outFull, $sb.ToString(), (New-Object Text.UTF8Encoding $false))
Write-Host "Wrote $OutFile (total $total, streak $current, best $best, xp $xp)."
