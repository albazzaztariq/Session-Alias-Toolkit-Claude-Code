#!/usr/bin/env pwsh
# Claude wrapper — resolves session aliases, launches picker for bare --resume
# NO param() block — $args must capture everything raw including -p, --resume etc.

$aliasFile = "$env:USERPROFILE\.claude-aliases.json"
$allArgs   = @($args)

# ── Read toolkit.env (same directory as this script) ─────────────────────
function Read-ToolkitEnv {
    $envFile = Join-Path $PSScriptRoot "toolkit.env"
    $config  = @{}
    if (Test-Path $envFile) {
        Get-Content $envFile | ForEach-Object {
            $line = $_.Trim()
            if ($line -and -not $line.StartsWith('#')) {
                $eqIdx = $line.IndexOf('=')
                if ($eqIdx -gt 0) {
                    $key = $line.Substring(0, $eqIdx).Trim()
                    $val = $line.Substring($eqIdx + 1).Trim()
                    $config[$key] = $val
                }
            }
        }
    }
    return $config
}

# ── Resolve how to invoke the real Claude CLI ────────────────────────────
function Get-ClaudeCommand {
    $cfg = Read-ToolkitEnv

    if ($cfg['INSTALL_TYPE'] -eq 'native' -and $cfg['CLAUDE_EXE']) {
        if (Test-Path $cfg['CLAUDE_EXE']) {
            return @{ Type = 'native'; Exe = $cfg['CLAUDE_EXE'] }
        }
    }

    if ($cfg['CLI_JS']) {
        $node = if ($cfg['NODE_EXE']) { $cfg['NODE_EXE'] } else { "node.exe" }
        if (Test-Path $cfg['CLI_JS']) {
            return @{ Type = 'npm'; Node = $node; Cli = $cfg['CLI_JS'] }
        }
    }

    # Auto-detect: npm install
    $npmCli = Join-Path $env:APPDATA "npm\node_modules\@anthropic-ai\claude-code\cli.js"
    if (Test-Path $npmCli) {
        $npmNode = Join-Path $env:APPDATA "npm\node.exe"
        $node = if (Test-Path $npmNode) { $npmNode } else { "node.exe" }
        return @{ Type = 'npm'; Node = $node; Cli = $npmCli }
    }

    # Auto-detect: native binary on PATH (skip our own directory)
    $myDir = $PSScriptRoot
    $found = Get-Command "claude" -ErrorAction SilentlyContinue |
             Where-Object { $_.Source -and (Split-Path $_.Source) -ne $myDir } |
             Select-Object -First 1
    if ($found) {
        return @{ Type = 'native'; Exe = $found.Source }
    }

    Write-Host "Error: Claude Code CLI not found." -ForegroundColor Red
    Write-Host "Run install.ps1 or create toolkit.env in $PSScriptRoot" -ForegroundColor DarkGray
    exit 1
}

# ── Invoke Claude with resolved args ─────────────────────────────────────
function Invoke-Claude {
    param([array]$Arguments)
    $cmd = Get-ClaudeCommand
    if ($cmd.Type -eq 'native') {
        & $cmd.Exe @Arguments
    } else {
        & $cmd.Node $cmd.Cli @Arguments
    }
    exit $LASTEXITCODE
}

# ── Detect bare --resume ─────────────────────────────────────────────────
$hasResume      = $false
$resumeHasValue = $false
$resumeIdx      = -1

for ($i = 0; $i -lt $allArgs.Count; $i++) {
    if ($allArgs[$i] -eq "--resume" -or $allArgs[$i] -eq "-r") {
        $hasResume = $true
        $resumeIdx = $i
        if (($i + 1) -lt $allArgs.Count) {
            $next = [string]$allArgs[$i + 1]
            if (-not $next.StartsWith("-")) { $resumeHasValue = $true }
        }
    }
}

# ── Bare --resume: launch custom picker ──────────────────────────────────
if ($hasResume -and -not $resumeHasValue) {
    $pickedUUID = & (Join-Path $PSScriptRoot "claude-pick.ps1")
    if ($LASTEXITCODE -ne 0 -or -not $pickedUUID) {
        Write-Host "Cancelled."
        exit 1
    }

    $finalArgs = @()
    for ($i = 0; $i -lt $allArgs.Count; $i++) {
        $finalArgs += $allArgs[$i]
        if ($allArgs[$i] -eq "--resume" -or $allArgs[$i] -eq "-r") {
            $finalArgs += $pickedUUID
        }
    }
    Invoke-Claude $finalArgs
}

# ── Normal path: resolve aliases ─────────────────────────────────────────
$finalArgs = @()
for ($i = 0; $i -lt $allArgs.Count; $i++) {
    if (($allArgs[$i] -eq "--resume" -or $allArgs[$i] -eq "-r") -and ($i + 1) -lt $allArgs.Count) {
        $finalArgs += $allArgs[$i]
        $i++
        $val = [string]$allArgs[$i]
        if ($val -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') {
            if (Test-Path $aliasFile) {
                try {
                    $a = Get-Content $aliasFile -Raw | ConvertFrom-Json
                    if ($a.PSObject.Properties.Name -contains $val) { $val = [string]$a.$val }
                } catch {}
            }
        }
        $finalArgs += $val
    } else {
        $finalArgs += $allArgs[$i]
    }
}

Invoke-Claude $finalArgs
