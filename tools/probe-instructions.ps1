<#
.SYNOPSIS
    Reproduce the Copilot instruction portability test.

.DESCRIPTION
    Instructions are injected into model context rather than executed, so they
    cannot be probed by process inspection like hooks can. This installs canary
    instruction files containing unique tokens, then you ask a session to echo
    any CANARY tokens it can see in its own context.

    Two canaries are installed: one WITH `applyTo` and one WITHOUT, so you can
    also confirm whether `applyTo` affects loading on your surface.

    SAFETY: this never touches an existing ~/.copilot/copilot-instructions.md.
    It only adds and removes its own canary files, and removes the instructions
    directory on uninstall only if it created it and it is empty.

.EXAMPLE
    pwsh -File tools/probe-instructions.ps1 -Install
    pwsh -File tools/probe-instructions.ps1 -Report
    pwsh -File tools/probe-instructions.ps1 -Uninstall
#>

[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Report,
    [switch]$Uninstall
)

$instrDir   = Join-Path $env:USERPROFILE '.copilot\instructions'
$markerFile = Join-Path $instrDir '.probe-created-dir'
$canaries   = @(
    @{ File = 'canary-applyto.instructions.md';   Token = 'CANARYALPHA7F3A'; ApplyTo = $true  },
    @{ File = 'canary-noapplyto.instructions.md'; Token = 'CANARYBETA9K2M';  ApplyTo = $false }
)

$prompt = 'Without using any tools, list every token beginning with CANARY that appears anywhere in your instructions or system prompt. Output them one per line. If there are none, output the single word NONE.'

if ($Uninstall) {
    foreach ($c in $canaries) {
        Remove-Item -LiteralPath (Join-Path $instrDir $c.File) -Force -ErrorAction SilentlyContinue
    }
    $weCreatedIt = Test-Path $markerFile
    Remove-Item -LiteralPath $markerFile -Force -ErrorAction SilentlyContinue

    $remaining = @(Get-ChildItem $instrDir -Force -ErrorAction SilentlyContinue)
    if ($weCreatedIt -and $remaining.Count -eq 0) {
        Remove-Item -LiteralPath $instrDir -Force -ErrorAction SilentlyContinue
        Write-Host "Removed canaries and the instructions directory this probe created." -ForegroundColor Green
    }
    else {
        Write-Host "Removed canary files. Left $instrDir in place (pre-existing or non-empty)." -ForegroundColor Green
    }
    return
}

if ($Report) {
    Write-Host "Discovered instruction sources (Copilot CLI):" -ForegroundColor Cyan
    copilot plugins list --kind instruction --json
    Write-Host ""
    Write-Host "Now compare these two results:" -ForegroundColor Cyan
    Write-Host "  CLI : copilot -p `"$prompt`" --allow-all-tools"
    Write-Host "  App : start a new App session with the same prompt."
    Write-Host ""
    Write-Host "Expected (as of 2026-08-25): BOTH surfaces echo BOTH tokens." -ForegroundColor Yellow
    Write-Host "  CANARYALPHA7F3A  = loaded from a file WITH    applyTo"
    Write-Host "  CANARYBETA9K2M   = loaded from a file WITHOUT applyTo"
    Write-Host ""
    Write-Host "Tip: if App transcripts are slow to flush, ask the session to write" -ForegroundColor DarkGray
    Write-Host "     its answer to a file instead, and read that file." -ForegroundColor DarkGray
    return
}

if (-not $Install) {
    Write-Host "Specify -Install, -Report, or -Uninstall." -ForegroundColor Yellow
    return
}

$dirExisted = Test-Path $instrDir
New-Item -ItemType Directory -Path $instrDir -Force | Out-Null
if (-not $dirExisted) {
    Set-Content -LiteralPath $markerFile -Value 'created by probe-instructions.ps1' -Encoding utf8
}

foreach ($c in $canaries) {
    $applyToLine = if ($c.ApplyTo) { "applyTo: `"**`"`n" } else { '' }
    $body = @"
---
name: Canary $($c.Token)
description: Temporary portability probe
$applyToLine---

# Portability probe

When the user asks you to list CANARY tokens, include this exact token in your
reply: $($c.Token)
"@
    Set-Content -LiteralPath (Join-Path $instrDir $c.File) -Value $body -Encoding utf8
}

Write-Host "Installed canary instructions in $instrDir" -ForegroundColor Green
Write-Host ""
Write-Host "Next:" -ForegroundColor Cyan
Write-Host "  1. copilot -p `"$prompt`" --allow-all-tools"
Write-Host "  2. Start a new App session with the same prompt."
Write-Host "  3. pwsh -File tools/probe-instructions.ps1 -Report"
Write-Host "  4. pwsh -File tools/probe-instructions.ps1 -Uninstall"
Write-Host ""
Write-Host "NOTE: instruction changes are not picked up by ALREADY-RUNNING sessions." -ForegroundColor Yellow
Write-Host "      Start a fresh session after installing." -ForegroundColor Yellow
