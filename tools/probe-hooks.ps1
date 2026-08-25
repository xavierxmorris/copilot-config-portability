<#
.SYNOPSIS
    Reproduce the Copilot hook portability tests.

.DESCRIPTION
    Installs probe hooks into ~/.copilot/hooks/ that record which runtime
    invoked them, then reports results so you can verify whether user-level
    hooks fire in Copilot CLI, the Copilot App, or both.

    Surfaces are distinguished by the resolving copilot.exe IMAGE PATH, not by
    process ancestry — launching the CLI from inside an App-hosted shell
    inherits github.exe as an ancestor and yields a false positive.

.EXAMPLE
    pwsh -File tools/probe-hooks.ps1 -Install
    # then start a standalone CLI session and an App session, then:
    pwsh -File tools/probe-hooks.ps1 -Report
    pwsh -File tools/probe-hooks.ps1 -Uninstall
#>

[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Report,
    [switch]$Uninstall
)

$hookDir = Join-Path $env:USERPROFILE '.copilot\hooks'
$logPath = Join-Path $hookDir 'probe.log'

if ($Uninstall) {
    foreach ($f in @('probe-log.ps1', 'probe-camel.json', 'probe-pascal.json', 'probe.log')) {
        Remove-Item -LiteralPath (Join-Path $hookDir $f) -Force -ErrorAction SilentlyContinue
    }
    Write-Host "Removed probe files from $hookDir" -ForegroundColor Green
    if ((Get-ChildItem $hookDir -Force -ErrorAction SilentlyContinue).Count -eq 0) {
        Remove-Item -LiteralPath $hookDir -Force -ErrorAction SilentlyContinue
        Write-Host "Removed empty $hookDir" -ForegroundColor Green
    }
    return
}

if ($Report) {
    if (-not (Test-Path $logPath)) {
        Write-Host "No probe log found. No hooks fired (or none installed)." -ForegroundColor Yellow
        return
    }
    Get-Content $logPath | ForEach-Object {
        $o = $_ | ConvertFrom-Json
        [pscustomobject]@{
            Surface = $o.surface
            Marker  = $o.marker
            Runtime = Split-Path $o.runtime -Parent
        }
    } | Format-Table -AutoSize
    return
}

if (-not $Install) {
    Write-Host "Specify -Install, -Report, or -Uninstall." -ForegroundColor Yellow
    return
}

New-Item -ItemType Directory -Path $hookDir -Force | Out-Null

$logger = @'
param([Parameter(Mandatory=$true)][string]$Marker)
$ErrorActionPreference = 'SilentlyContinue'
$payload = ''
try { $payload = [Console]::In.ReadToEnd() } catch { }
if ($payload.Length -gt 600) { $payload = $payload.Substring(0, 600) }
$chain = @(); $runtime = ''
try {
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$PID"
    for ($i = 0; $i -lt 8 -and $p; $i++) {
        $chain += $p.Name
        if ($p.Name -eq 'copilot.exe' -and -not $runtime) { $runtime = $p.ExecutablePath }
        $p = Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ParentProcessId)"
    }
} catch { }
$entry = [pscustomobject]@{
    ts      = (Get-Date).ToString('o')
    marker  = $Marker
    surface = $(if ($runtime -like '*github-copilot-sdk*') { 'APP-RUNTIME' }
                elseif ($runtime -like '*WinGet*') { 'STANDALONE-CLI' }
                else { 'UNKNOWN' })
    runtime = $runtime
    chain   = ($chain -join ' <- ')
    payload = $payload
}
$log = Join-Path $env:USERPROFILE '.copilot\hooks\probe.log'
$line = $entry | ConvertTo-Json -Compress -Depth 5
for ($try = 0; $try -lt 10; $try++) {
    try { Add-Content -LiteralPath $log -Value $line -Encoding utf8 -ErrorAction Stop; break }
    catch { Start-Sleep -Milliseconds 60 }
}
'@

$loggerPath = Join-Path $hookDir 'probe-log.ps1'
Set-Content -LiteralPath $loggerPath -Value $logger -Encoding utf8

$esc = $loggerPath.Replace('\', '\\')

$camel = @"
{
  "version": 1,
  "hooks": {
    "sessionStart": [
      { "type": "command",
        "powershell": "pwsh -NoProfile -File \`"$esc\`" -Marker camel-sessionStart",
        "timeoutSec": 20 }
    ],
    "preToolUse": [
      { "type": "command",
        "powershell": "pwsh -NoProfile -File \`"$esc\`" -Marker camel-preToolUse",
        "timeoutSec": 20 }
    ]
  }
}
"@

$pascal = @"
{
  "hooks": {
    "SessionStart": [
      { "type": "command",
        "command": "pwsh -NoProfile -File \`"$esc\`" -Marker pascal-SessionStart",
        "timeout": 20 }
    ],
    "PreToolUse": [
      { "type": "command",
        "command": "pwsh -NoProfile -File \`"$esc\`" -Marker pascal-PreToolUse",
        "timeout": 20 }
    ]
  }
}
"@

Set-Content -LiteralPath (Join-Path $hookDir 'probe-camel.json')  -Value $camel  -Encoding utf8
Set-Content -LiteralPath (Join-Path $hookDir 'probe-pascal.json') -Value $pascal -Encoding utf8
Remove-Item -LiteralPath $logPath -Force -ErrorAction SilentlyContinue

Write-Host "Installed probe hooks in $hookDir" -ForegroundColor Green
Write-Host ""
Write-Host "Next:" -ForegroundColor Cyan
Write-Host "  1. Run a standalone CLI session that uses a tool, e.g.:"
Write-Host "     copilot -p 'run: echo probe' --allow-all-tools"
Write-Host "  2. Start a session in the Copilot App that runs a shell command."
Write-Host "  3. pwsh -File tools/probe-hooks.ps1 -Report"
Write-Host "  4. pwsh -File tools/probe-hooks.ps1 -Uninstall"
