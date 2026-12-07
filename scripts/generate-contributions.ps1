<#
.SYNOPSIS  Generates the animated "Activity" contribution SVG (16-bit handheld HUD) from real GitHub contribution data.
.EXAMPLE   pwsh ./scripts/generate-contributions.ps1 -Login BloodSkyVenerable -OutFile assets/contributions.svg
           (needs env GITHUB_TOKEN; in GitHub Actions use secrets.GITHUB_TOKEN)
.EXAMPLE   ./scripts/generate-contributions.ps1 -DataFile sample.json -OutFile out.svg   (offline test)
NOTE: keep this file ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI).
#>
param(
    [string]$Login = 'BloodSkyVenerable',
    [string]$OutFile = 'assets/contributions.svg',
    [string]$DataFile = '',
    [string]$ReadmePath = ''
)
$ErrorActionPreference = 'Stop'

function Get-DateStr($v) {
    if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    return [string]$v
}

$glyphs = @{
    'A' = @('.###.','#...#','#...#','#####','#...#','#...#','#...#')
    'C' = @('.####','#....','#....','#....','#....','#....','.####')
    'I' = @('.###.','..#..','..#..','..#..','..#..','..#..','.###.')
    'T' = @('#####','..#..','..#..','..#..','..#..','..#..','..#..')
    'V' = @('#...#','#...#','#...#','#...#','.#.#.','.#.#.','..#..')
    'Y' = @('#...#','#...#','.#.#.','..#..','..#..','..#..','..#..')
    ' ' = @('.....','.....','.....','.....','.....','.....','.....')
}

function Draw-PixelText($text, $x, $y, $px, $fill, $shadow) {
    $up = ([string]$text).ToUpper()
    $sbMain = New-Object System.Text.StringBuilder
    $sbShad = New-Object System.Text.StringBuilder
    $shOff = [Math]::Max(1, [int][Math]::Floor($px / 2))
    $cx = $x
    foreach ($ch in $up.ToCharArray()) {
        $key = [string]$ch
        if (-not $glyphs.ContainsKey($key)) { $key = ' ' }
        $rows = $glyphs[$key]
        for ($r = 0; $r -lt 7; $r++) {
            $line = $rows[$r]
            $c = 0
            while ($c -lt 5) {
                if ($line[$c] -eq '#') {
                    $run = 1
                    while (($c + $run) -lt 5 -and $line[$c + $run] -eq '#') { $run++ }
                    $rx = $cx + $c * $px
                    $ry = $y + $r * $px
                    $rw = $run * $px
                    if ($shadow) {
                        [void]$sbShad.Append("<rect x=`"$($rx + $shOff)`" y=`"$($ry + $shOff)`" width=`"$rw`" height=`"$px`"/>")
                    }
                    [void]$sbMain.Append("<rect x=`"$rx`" y=`"$ry`" width=`"$rw`" height=`"$px`"/>")
                    $c += $run
                } else {
                    $c++
                }
            }
        }
        $cx += 6 * $px
    }
    $out = ''
    if ($shadow) { $out += "<g fill=`"$shadow`">$($sbShad.ToString())</g>" }
    $out += "<g fill=`"$fill`">$($sbMain.ToString())</g>"
    return $out
}

function Draw-PixelFrame($w, $h) {
    $s = "<rect x=`"4`" y=`"0`" width=`"$($w - 8)`" height=`"$h`" fill=`"#0a0d0c`"/>"
    $s += "<rect x=`"0`" y=`"4`" width=`"$w`" height=`"$($h - 8)`" fill=`"#0a0d0c`"/>"
    $s += "<rect x=`"2`" y=`"2`" width=`"$($w - 4)`" height=`"$($h - 4)`" fill=`"#0a0d0c`"/>"
    $s += "<rect x=`"4`" y=`"2`" width=`"$($w - 8)`" height=`"$($h - 4)`" fill=`"#3b4844`"/>"
    $s += "<rect x=`"2`" y=`"4`" width=`"$($w - 4)`" height=`"$($h - 8)`" fill=`"#3b4844`"/>"
    $s += "<rect x=`"4`" y=`"4`" width=`"$($w - 8)`" height=`"$($h - 8)`" fill=`"#0a0d0c`"/>"
    $s += "<rect x=`"5`" y=`"5`" width=`"$($w - 10)`" height=`"$($h - 10)`" fill=`"#141918`"/>"
    $s += "<rect x=`"5`" y=`"5`" width=`"$($w - 10)`" height=`"1`" fill=`"#52625d`"/>"
    $s += "<rect x=`"5`" y=`"5`" width=`"1`" height=`"$($h - 10)`" fill=`"#52625d`"/>"
    return $s
}

# ---------- get data ----------
if ($DataFile) {
    $dataFull = if ([IO.Path]::IsPathRooted($DataFile)) { $DataFile } else { Join-Path $PWD.Path $DataFile }
    $json = Get-Content $dataFull -Raw -Encoding UTF8 | ConvertFrom-Json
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
foreach ($d in $days) { if ($d.contributionCount -gt $max) { $max = $d.contributionCount } }
$best = 0; $run = 0
foreach ($d in $days) { if ($d.contributionCount -gt 0) { $run++; if ($run -gt $best) { $best = $run } } else { $run = 0 } }
$current = 0
for ($i = $days.Count - 1; $i -ge 0; $i--) {
    if ($days[$i].contributionCount -gt 0) { $current++ }
    elseif ($i -eq $days.Count - 1) { continue }   # today may still be empty
    else { break }
}

$XP_PER_CONTRIBUTION = 10
$xp = $total * $XP_PER_CONTRIBUTION

# ---------- drawing ----------
$mono = "ui-monospace, 'Cascadia Mono', 'SF Mono', Menlo, Consolas, monospace"
$W = 900; $H = 224; $gx = 56; $gy = 78; $step = 15
$gw = $weeks.Count * $step - 3
$gh = 7 * $step - 3
$ramp = @('#1e3a28', '#2d613e', '#459457', '#73d977')
$sb = New-Object System.Text.StringBuilder
[void]$sb.Append("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$W`" height=`"$H`" viewBox=`"0 0 $W $H`" font-family=`"$mono`" shape-rendering=`"crispEdges`">")
[void]$sb.Append("<defs>")
[void]$sb.Append("<clipPath id=`"grid-clip`"><rect x=`"$($gx - 2)`" y=`"$($gy - 2)`" width=`"$($gw + 4)`" height=`"$($gh + 4)`"/></clipPath>")
[void]$sb.Append("<linearGradient id=`"sweep`" x1=`"0`" y1=`"0`" x2=`"1`" y2=`"0`"><stop offset=`"0`" stop-color=`"#6abf69`" stop-opacity=`"0`"/><stop offset=`"0.5`" stop-color=`"#6abf69`" stop-opacity=`"0.20`"/><stop offset=`"1`" stop-color=`"#6abf69`" stop-opacity=`"0`"/></linearGradient>")
[void]$sb.Append("</defs>")
[void]$sb.Append((Draw-PixelFrame $W $H))

[void]$sb.Append((Draw-PixelText 'ACTIVITY' 24 18 3 '#e2dfd4' '#0a0d0c'))
[void]$sb.Append("<text x=`"876`" y=`"34`" text-anchor=`"end`" font-size=`"11.5`"><tspan fill=`"#e2dfd4`" font-weight=`"700`">$total</tspan><tspan fill=`"#7f8c84`"> commits</tspan><tspan fill=`"#52625d`">  /  </tspan><tspan fill=`"#d9a659`" font-weight=`"700`">$xp xp</tspan><tspan fill=`"#52625d`">  /  </tspan><tspan fill=`"#7f8c84`">streak </tspan><tspan fill=`"#6abf69`" font-weight=`"700`">${current}d</tspan><tspan fill=`"#52625d`">  /  </tspan><tspan fill=`"#7f8c84`">best </tspan><tspan fill=`"#d9a659`" font-weight=`"700`">${best}d</tspan></text>")

# month labels
$prevMonth = -1
for ($i = 0; $i -lt $weeks.Count; $i++) {
    $first = @($weeks[$i].contributionDays)[0]
    if (-not $first) { continue }
    $dt = [datetime]::Parse((Get-DateStr $first.date), [Globalization.CultureInfo]::InvariantCulture)
    if ($dt.Month -ne $prevMonth -and ($i -lt $weeks.Count - 2)) {
        [void]$sb.Append("<text x=`"$($gx + $i * $step)`" y=`"$($gy - 18)`" font-size=`"10`" fill=`"#7f8c84`">$($dt.ToString('MMM', [Globalization.CultureInfo]::InvariantCulture).ToLower())</text>")
        $prevMonth = $dt.Month
    }
}
foreach ($dl in @(@(1, 'mon'), @(3, 'wed'), @(5, 'fri'))) {
    [void]$sb.Append("<text x=`"24`" y=`"$($gy + $dl[0] * $step + 10)`" font-size=`"9.5`" fill=`"#7f8c84`">$($dl[1])</text>")
}

# cells
$inv = [Globalization.CultureInfo]::InvariantCulture
$pings = @()
for ($i = 0; $i -lt $weeks.Count; $i++) {
    foreach ($d in @($weeks[$i].contributionDays)) {
        $cnt = [int]$d.contributionCount
        $dStr = Get-DateStr $d.date
        $x = $gx + $i * $step; $y = $gy + [int]$d.weekday * $step
        if ($cnt -gt 0) {
            $ratio = $cnt / $max
            $lvl = 0; if ($ratio -gt 0.75) { $lvl = 3 } elseif ($ratio -gt 0.5) { $lvl = 2 } elseif ($ratio -gt 0.25) { $lvl = 1 }
            $col = $ramp[$lvl]
            $cx = $x + 6
            $hit = ([Math]::Round([Math]::Max(0, ($cx + 33) / 920.0 * 6.0), 2)).ToString('0.##', $inv)
            $glintBegin = ([Math]::Round((($i + [int]$d.weekday) % 6) * 0.4, 2)).ToString('0.##', $inv)
            [void]$sb.Append("<rect x=`"$x`" y=`"$y`" width=`"12`" height=`"12`" fill=`"$col`"><animate attributeName=`"fill`" values=`"$col;#b9f6b4;$col;$col`" keyTimes=`"0;0.04;0.24;1`" dur=`"6s`" begin=`"${hit}s`" repeatCount=`"indefinite`"/><title>$($dStr): $cnt commits</title></rect>")
            [void]$sb.Append("<rect x=`"$($x + 2)`" y=`"$($y + 2)`" width=`"2`" height=`"2`" fill=`"#d9f9d7`"><animate attributeName=`"opacity`" values=`"0.25;0.9;0.25`" dur=`"2.6s`" begin=`"${glintBegin}s`" repeatCount=`"indefinite`"/></rect>")
            $pings += [pscustomobject]@{ x = $x; y = $y; hit = $hit; date = $dStr; cnt = $cnt; row = [int]$d.weekday }
        } else {
            [void]$sb.Append("<rect x=`"$x`" y=`"$y`" width=`"12`" height=`"12`" fill=`"#1c2321`"/>")
        }
    }
}

# subtle radar sweep clipped to grid
[void]$sb.Append("<g clip-path=`"url(#grid-clip)`"><rect x=`"-60`" y=`"$gy`" width=`"54`" height=`"$gh`" fill=`"url(#sweep)`"><animate attributeName=`"x`" from=`"-60`" to=`"860`" dur=`"6s`" repeatCount=`"indefinite`"/></rect></g>")

# pixel ping rings on contributed days, synced with radar sweep
if ($pings.Count -gt 0) {
    [void]$sb.Append("<g clip-path=`"url(#grid-clip)`">")
    foreach ($p in $pings) {
        $px = $p.x; $py = $p.y; $ph = $p.hit
        [void]$sb.Append("<rect x=`"$px`" y=`"$py`" width=`"12`" height=`"12`" fill=`"none`" stroke=`"#8ce88a`" stroke-width=`"1`" opacity=`"0`"><animate attributeName=`"x`" values=`"$px;$($px - 6);$($px - 6)`" keyTimes=`"0;0.22;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/><animate attributeName=`"y`" values=`"$py;$($py - 6);$($py - 6)`" keyTimes=`"0;0.22;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/><animate attributeName=`"width`" values=`"12;24;24`" keyTimes=`"0;0.22;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/><animate attributeName=`"height`" values=`"12;24;24`" keyTimes=`"0;0.22;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/><animate attributeName=`"opacity`" values=`"0.9;0;0`" keyTimes=`"0;0.22;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/></rect>")
    }
    [void]$sb.Append("</g>")

    # radar-synced hovering +XP labels for the latest 6 active days
    $latestPings = @($pings | Sort-Object date -Descending | Select-Object -First 6)
    foreach ($p in $latestPings) {
        $tx = [Math]::Max(44, [Math]::Min(856, $p.x + 6))
        $yStart = $p.y - 2
        $yEnd = if ($p.row -eq 0) { $p.y - 13 } else { $p.y - 16 }
        $ph = $p.hit
        [void]$sb.Append("<text x=`"$tx`" y=`"$yStart`" text-anchor=`"middle`" font-size=`"9.5`" font-weight=`"700`" fill=`"#d9a659`" stroke=`"#0a0d0c`" stroke-width=`"2.5`" paint-order=`"stroke`" opacity=`"0`">+$($p.cnt * $XP_PER_CONTRIBUTION) xp<animate attributeName=`"y`" values=`"$yStart;$yEnd;$yEnd`" keyTimes=`"0;0.34;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/><animate attributeName=`"opacity`" values=`"0;1;1;0;0`" keyTimes=`"0;0.04;0.24;0.34;1`" dur=`"6s`" begin=`"${ph}s`" repeatCount=`"indefinite`"/></text>")
    }
}

# legend + footer
$ly = $gy + 7 * $step + 16
[void]$sb.Append("<text x=`"24`" y=`"$($ly + 10)`" font-size=`"10`" fill=`"#52625d`">updated $((Get-Date).ToString('yyyy-MM-dd'))</text>")
[void]$sb.Append("<text x=`"738`" y=`"$($ly + 10)`" font-size=`"10`" fill=`"#7f8c84`">less</text>")
$lx = 768
foreach ($c in (@('#1c2321') + $ramp)) { [void]$sb.Append("<rect x=`"$lx`" y=`"$ly`" width=`"12`" height=`"12`" fill=`"$c`"/>"); $lx += 15 }
[void]$sb.Append("<text x=`"$($lx + 4)`" y=`"$($ly + 10)`" font-size=`"10`" fill=`"#7f8c84`">more</text>")
[void]$sb.Append("</svg>")

$outFull = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $PWD.Path $OutFile }
$dir = Split-Path $outFull -Parent
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
[IO.File]::WriteAllText($outFull, $sb.ToString(), (New-Object Text.UTF8Encoding $false))
Write-Host "Wrote $OutFile (total $total, streak $current, best $best)."

if ($ReadmePath) {
    $readmeFull = if ([IO.Path]::IsPathRooted($ReadmePath)) { $ReadmePath } else { Join-Path $PWD.Path $ReadmePath }
    if (-not (Test-Path $readmeFull)) { throw "README not found: $readmeFull" }
    $readmeText = [IO.File]::ReadAllText($readmeFull, (New-Object Text.UTF8Encoding $false))
    $dPattern = '<!-- ACTIVITY:DAYS:START -->.*?<!-- ACTIVITY:DAYS:END -->'
    $reOpts = [Text.RegularExpressions.RegexOptions]::Singleline
    if (-not [regex]::IsMatch($readmeText, $dPattern, $reOpts)) { throw "Missing ACTIVITY:DAYS markers in $ReadmePath" }

    $sortedDays = @($pings | Sort-Object date -Descending)
    if ($sortedDays.Count -eq 0) {
        $daysHtml = '<sub>no contributions yet</sub>'
    } else {
        $allLinks = @($sortedDays | ForEach-Object {
            "<a href=`"https://github.com/$Login`?tab=overview&amp;from=$($_.date)&amp;to=$($_.date)`">$($_.date) ($($_.cnt))</a>"
        })
        $topLinks = @($allLinks | Select-Object -First 5)
        $daysHtml = "<sub>jump to day: $($topLinks -join ' &#183; ')</sub>"
        if ($allLinks.Count -gt 5) {
            $daysHtml += "`n<details><summary>all active days ($($allLinks.Count))</summary><p>$($allLinks -join ' &#183; ')</p></details>"
        }
    }
    $daysBlock = "<!-- ACTIVITY:DAYS:START -->`n$daysHtml`n<!-- ACTIVITY:DAYS:END -->"
    $readmeText = [regex]::Replace($readmeText, $dPattern, { param($m) $daysBlock }, $reOpts)
    [IO.File]::WriteAllText($readmeFull, $readmeText, (New-Object Text.UTF8Encoding $false))
    Write-Host "Updated clickable day links in $ReadmePath ($($sortedDays.Count) active days)."
}
