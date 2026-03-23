#!/usr/bin/env pwsh
# Claude session alias + context hints manager

param(
    [Parameter(Mandatory=$true)]
    [ValidateSet("add", "remove", "list", "hint")]
    [string]$Action,

    [string]$Name,
    [string]$Value
)

$aliasFile = Join-Path $env:USERPROFILE ".claude-aliases.json"

# ── Helpers ───────────────────────────────────────────────────────────────

function Load-Json {
    param([string]$Path)
    if (Test-Path $Path) {
        return Get-Content $Path -Raw | ConvertFrom-Json
    }
    return $null
}

function Get-ProjectDir {
    $projectsRoot = Join-Path $env:USERPROFILE ".claude\projects"
    $cwd = (Get-Location).Path
    $dirName = $cwd.Replace('\', '-').Replace('/', '-').Replace(':', '-')
    return Join-Path $projectsRoot $dirName
}

function Resolve-ToUUID {
    param([string]$NameOrUUID)
    # Already a UUID?
    if ($NameOrUUID -match '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') {
        return $NameOrUUID
    }
    # Try alias lookup
    $aliases = Load-Json $aliasFile
    if ($aliases -and $aliases.PSObject.Properties.Name -contains $NameOrUUID) {
        return [string]$aliases.$NameOrUUID
    }
    return $null
}

# ── Load aliases ──────────────────────────────────────────────────────────
$aliases = Load-Json $aliasFile
if (-not $aliases) { $aliases = New-Object PSObject }

# ── Actions ───────────────────────────────────────────────────────────────

switch ($Action) {
    "add" {
        if (-not $Name -or -not $Value) {
            Write-Error "Usage: claude-alias add <alias-name> <session-uuid>"
            exit 1
        }
        $aliases | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
        $aliases | ConvertTo-Json | Set-Content $aliasFile -Encoding UTF8
        Write-Host "Added alias: $Name -> $Value" -ForegroundColor Green
    }

    "remove" {
        if (-not $Name) {
            Write-Error "Usage: claude-alias remove <alias-name>"
            exit 1
        }
        if ($aliases.PSObject.Properties.Name -contains $Name) {
            $aliases.PSObject.Properties.Remove($Name)
            $aliases | ConvertTo-Json | Set-Content $aliasFile -Encoding UTF8
            Write-Host "Removed alias: $Name" -ForegroundColor Green
        } else {
            Write-Warning "Alias '$Name' not found"
        }
    }

    "list" {
        if ($aliases.PSObject.Properties.Count -eq 0) {
            Write-Host "No aliases defined." -ForegroundColor DarkGray
        } else {
            Write-Host "`nAliases:" -ForegroundColor Cyan
            $aliases.PSObject.Properties | ForEach-Object {
                Write-Host "  $($_.Name) " -NoNewline -ForegroundColor Green
                Write-Host "-> $($_.Value)" -ForegroundColor White
            }
            Write-Host ""
        }
    }

    "hint" {
        $projectDir = Get-ProjectDir
        $hintsFile  = Join-Path $projectDir "session-hints.json"
        $hints      = Load-Json $hintsFile
        if (-not $hints) { $hints = New-Object PSObject }

        if (-not $Name) {
            # List all hints for current project
            if ($hints.PSObject.Properties.Count -eq 0) {
                Write-Host "No hints defined for this project." -ForegroundColor DarkGray
            } else {
                Write-Host "`nContext hints (this project):" -ForegroundColor Cyan
                # Reverse-lookup alias names for display
                $uuidToAlias = @{}
                if (Test-Path $aliasFile) {
                    $a = Load-Json $aliasFile
                    foreach ($p in $a.PSObject.Properties) { $uuidToAlias[$p.Value] = $p.Name }
                }
                foreach ($prop in $hints.PSObject.Properties) {
                    $uuid  = $prop.Name
                    $val   = $prop.Value
                    $kw    = if ($val -is [array]) { $val -join ", " }
                            elseif ($val.hints) { if ($val.hints -is [array]) { $val.hints -join ", " } else { $val.hints } }
                            else { [string]$val }
                    $manual = if ($val.manual) { " [manual]" } else { "" }
                    $label = if ($uuidToAlias.ContainsKey($uuid)) { "$($uuidToAlias[$uuid])  ($($uuid.Substring(0,8))...)" } else { $uuid }
                    Write-Host "  $label " -NoNewline -ForegroundColor White
                    Write-Host "  $kw" -NoNewline -ForegroundColor Yellow
                    Write-Host $manual -ForegroundColor DarkGray
                }
                Write-Host ""
            }
            exit 0
        }

        # Resolve target to UUID
        $uuid = Resolve-ToUUID $Name
        if (-not $uuid) {
            Write-Error "Cannot resolve '$Name' to a session UUID. Use a UUID or an alias name."
            exit 1
        }

        if (-not $Value) {
            # Show hints for this session
            if ($hints.PSObject.Properties.Name -contains $uuid) {
                $val = $hints.$uuid
                $kw = if ($val -is [array]) { $val -join ", " }
                      elseif ($val.hints) { if ($val.hints -is [array]) { $val.hints -join ", " } else { $val.hints } }
                      else { [string]$val }
                Write-Host "Hints for $($Name): " -NoNewline -ForegroundColor Cyan
                Write-Host $kw -ForegroundColor Yellow
            } else {
                Write-Host "No hints set for $Name" -ForegroundColor DarkGray
            }
            exit 0
        }

        # Set or clear hints
        if ($Value -eq "") {
            # Clear hints
            if ($hints.PSObject.Properties.Name -contains $uuid) {
                $hints.PSObject.Properties.Remove($uuid)
                $hints | ConvertTo-Json | Set-Content $hintsFile -Encoding UTF8
                Write-Host "Cleared hints for $Name" -ForegroundColor Green
            }
        } else {
            # Parse keywords: split on comma, trim whitespace
            $keywords = $Value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }
            $entry = [PSCustomObject]@{ hints = $keywords; manual = $true }
            $hints | Add-Member -NotePropertyName $uuid -NotePropertyValue $entry -Force
            $hints | ConvertTo-Json -Depth 3 | Set-Content $hintsFile -Encoding UTF8
            Write-Host "Set hints for $($Name): " -NoNewline -ForegroundColor Green
            Write-Host ($keywords -join ", ") -ForegroundColor Yellow
        }
    }
}
