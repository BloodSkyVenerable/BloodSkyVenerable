<#
.SYNOPSIS  Syncs the Quest Log banner and body sections from learning-hub into the profile README.md.
.EXAMPLE   pwsh ./scripts/sync-hub.ps1 -Owner BloodSkyVenerable -HubRepo learning-hub -ReadmePath README.md
.EXAMPLE   ./scripts/sync-hub.ps1 -LocalHubReadme ..\README.md   (offline test)
NOTE: keep this file ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI).
#>
param(
    [string]$Owner = 'BloodSkyVenerable',
    [string]$HubRepo = 'learning-hub',
    [string]$ReadmePath = 'README.md',
    [string]$LocalHubReadme = ''
)
$ErrorActionPreference = 'Stop'

if ($LocalHubReadme) {
    $localFull = if ([IO.Path]::IsPathRooted($LocalHubReadme)) { $LocalHubReadme } else { Join-Path $PWD.Path $LocalHubReadme }
    $hubText = [IO.File]::ReadAllText($localFull, (New-Object Text.UTF8Encoding $false))
} else {
    $uri = "https://raw.githubusercontent.com/$Owner/$HubRepo/main/README.md"
    $hubText = [string](Invoke-RestMethod -Uri $uri -Headers @{ 'User-Agent' = 'profile-hub-sync' })
}

$raw = "https://raw.githubusercontent.com/$Owner/$HubRepo/main"
$web = "https://github.com/$Owner/$HubRepo"

$banner = "<p align=`"center`"><a href=`"$web`"><img src=`"$raw/assets/banner.svg`" alt=`"Quest Log`" width=`"100%`"></a></p>"

$marker = '## Active quests'
$idx = $hubText.IndexOf($marker)
if ($idx -ge 0) {
    $body = $hubText.Substring($idx).Trim()
} else {
    $body = ([regex]::Replace($hubText, '^\s*<p align="center">.*?</p>\s*', '', [Text.RegularExpressions.RegexOptions]::Singleline)).Trim()
}

$body = $body.Replace('src="assets/', "src=`"$raw/assets/")
$body = $body.Replace('href="tracks/', "href=`"$web/tree/main/tracks/")
$body = $body.Replace('](tracks/', "]($web/tree/main/tracks/")
$body = $body.Replace('](docs/GUIDE.md)', "]($web/blob/main/docs/GUIDE.md)")

$readmeFull = if ([IO.Path]::IsPathRooted($ReadmePath)) { $ReadmePath } else { Join-Path $PWD.Path $ReadmePath }
if (-not (Test-Path $readmeFull)) { throw "Profile README not found: $readmeFull" }
$readmeText = [IO.File]::ReadAllText($readmeFull, (New-Object Text.UTF8Encoding $false))

$bannerBlock = "<!-- HUB:BANNER:START -->`n$banner`n<!-- HUB:BANNER:END -->"
$bodyBlock = "<!-- HUB:BODY:START -->`n$body`n<!-- HUB:BODY:END -->"

$reOpts = [Text.RegularExpressions.RegexOptions]::Singleline
$bPattern = '<!-- HUB:BANNER:START -->.*?<!-- HUB:BANNER:END -->'
$mPattern = '<!-- HUB:BODY:START -->.*?<!-- HUB:BODY:END -->'
if (-not [regex]::IsMatch($readmeText, $bPattern, $reOpts)) { throw 'Missing HUB:BANNER markers in README.md' }
if (-not [regex]::IsMatch($readmeText, $mPattern, $reOpts)) { throw 'Missing HUB:BODY markers in README.md' }

$readmeText = [regex]::Replace($readmeText, $bPattern, { param($m) $bannerBlock }, $reOpts)
$readmeText = [regex]::Replace($readmeText, $mPattern, { param($m) $bodyBlock }, $reOpts)

[IO.File]::WriteAllText($readmeFull, $readmeText, (New-Object Text.UTF8Encoding $false))
Write-Host "Synced $ReadmePath from $Owner/$HubRepo."
