#!/usr/bin/env pwsh
# Session Alias Toolkit - GUI Installer
# Detects Claude Code, confirms paths, installs scripts, creates toolkit.env

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()

# Fix dark mode title bar contrast on Windows 11
try {
    Add-Type -MemberDefinition @"
[DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
"@ -Name "DwmApi" -Namespace "Win32Dark" -ErrorAction SilentlyContinue *>$null
} catch {}

function Set-DarkTitleBar {
    param($Form)
    try {
        $val = 1
        [Win32Dark.DwmApi]::DwmSetWindowAttribute($Form.Handle, 20, [ref]$val, 4) | Out-Null
    } catch {}
}

$scriptDir = $PSScriptRoot
$srcBin    = Join-Path $scriptDir "bin"

# ── Helpers ───────────────────────────────────────────────────────────────

function New-Label {
    param([string]$Text, [int]$X, [int]$Y, [int]$W = 400, [int]$H = 20,
          [System.Drawing.Font]$Font = $null)
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text     = $Text
    $lbl.Location = [System.Drawing.Point]::new($X, $Y)
    $lbl.Size     = [System.Drawing.Size]::new($W, $H)
    if ($Font) { $lbl.Font = $Font }
    return $lbl
}

function New-Btn {
    param([string]$Text, [int]$X, [int]$Y, [int]$W = 120, [int]$H = 32)
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text     = $Text
    $btn.Location = [System.Drawing.Point]::new($X, $Y)
    $btn.Size     = [System.Drawing.Size]::new($W, $H)
    return $btn
}

# ── Detect Claude Code ───────────────────────────────────────────────────

function Find-ClaudeCLI {
    $results = @()

    # Check npm install
    $npmCli = Join-Path $env:APPDATA "npm\node_modules\@anthropic-ai\claude-code\cli.js"
    if (Test-Path $npmCli) {
        $npmNode = Join-Path $env:APPDATA "npm\node.exe"
        $node = if (Test-Path $npmNode) { $npmNode } else { "node.exe" }
        $results += @{
            Type     = "npm"
            Display  = "npm (Node.js)"
            Path     = $npmCli
            NodeExe  = $node
            Detail   = "cli.js: $npmCli"
        }
    }

    # Check native binary on PATH
    $nativePaths = @()
    try {
        $found = Get-Command "claude" -ErrorAction SilentlyContinue -All
        foreach ($f in $found) {
            if ($f.Source -and $f.Source -match '\.(exe|cmd)$') {
                $content = $null
                if ($f.Source -match '\.cmd$') {
                    try { $content = Get-Content $f.Source -First 3 -ErrorAction SilentlyContinue } catch {}
                }
                if (-not $content -or ($content -join " ") -notmatch 'node|npm') {
                    $nativePaths += $f.Source
                }
            }
        }
    } catch {}

    foreach ($np in $nativePaths) {
        $results += @{
            Type    = "native"
            Display = "Native binary"
            Path    = $np
            Detail  = "Binary: $np"
        }
    }

    # Check common native locations
    $commonPaths = @(
        (Join-Path $env:USERPROFILE ".claude\local\claude.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\claude\claude.exe"),
        (Join-Path $env:ProgramFiles "Claude\claude.exe")
    )
    foreach ($cp in $commonPaths) {
        if ((Test-Path $cp) -and ($nativePaths -notcontains $cp)) {
            $results += @{
                Type    = "native"
                Display = "Native binary"
                Path    = $cp
                Detail  = "Binary: $cp"
            }
        }
    }

    return $results
}

# ══════════════════════════════════════════════════════════════════════════
# STEP 1: Welcome
# ══════════════════════════════════════════════════════════════════════════

$formWelcome = New-Object System.Windows.Forms.Form
$formWelcome.Text            = "Session Alias Toolkit - Installer"
$formWelcome.Size            = [System.Drawing.Size]::new(560, 380)
$formWelcome.StartPosition   = "CenterScreen"
$formWelcome.FormBorderStyle = "FixedDialog"
$formWelcome.MaximizeBox     = $false

$titleFont = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
$bodyFont  = New-Object System.Drawing.Font("Segoe UI", 10)
$smallFont = New-Object System.Drawing.Font("Segoe UI", 8.5)

$formWelcome.Controls.Add((New-Label "Session Alias Toolkit" 20 20 440 30 $titleFont))
$formWelcome.Controls.Add((New-Label "for Claude Code" 20 52 440 22 $bodyFont))

$desc = New-Object System.Windows.Forms.Label
$desc.Text     = "This installs a lightweight set of scripts that add:`n`n" +
                 "  - Session aliasing (friendly names for sessions)`n" +
                 "  - Visual session picker (arrow-key TUI)`n" +
                 "  - Context hints (keyword tags per session)`n`n" +
                 "Works with both npm and native Claude Code installs.`n" +
                 "Supports PowerShell and cmd.exe."
$desc.Location = [System.Drawing.Point]::new(20, 90)
$desc.Size     = [System.Drawing.Size]::new(440, 140)
$desc.Font     = $bodyFont
$formWelcome.Controls.Add($desc)

$btnInstall = New-Btn "Next" 310 295
$btnCancel  = New-Btn "Cancel"  440 295 80
$btnInstall.Add_Click({ $formWelcome.DialogResult = "OK" })
$btnCancel.Add_Click({  $formWelcome.DialogResult = "Cancel" })
$formWelcome.Controls.Add($btnInstall)
$formWelcome.Controls.Add($btnCancel)
$formWelcome.AcceptButton = $btnInstall
$formWelcome.CancelButton = $btnCancel

Set-DarkTitleBar $formWelcome
if ($formWelcome.ShowDialog() -ne "OK") { exit 0 }
$formWelcome.Dispose()

# ══════════════════════════════════════════════════════════════════════════
# STEP 1b: Install Mode
# ══════════════════════════════════════════════════════════════════════════

$formMode = New-Object System.Windows.Forms.Form
$formMode.Text            = "Install Mode"
$formMode.Size            = [System.Drawing.Size]::new(560, 440)
$formMode.StartPosition   = "CenterScreen"
$formMode.FormBorderStyle = "FixedDialog"
$formMode.MaximizeBox     = $false

$formMode.Controls.Add((New-Label "Choose Install Mode" 20 20 480 28 $titleFont))

# Wrapper mode
$rbWrapper = New-Object System.Windows.Forms.RadioButton
$rbWrapper.Text     = "Full integration  (Wrapper mode)"
$rbWrapper.Location = [System.Drawing.Point]::new(20, 65)
$rbWrapper.Size     = [System.Drawing.Size]::new(480, 22)
$rbWrapper.Font     = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$rbWrapper.Checked  = $true
$formMode.Controls.Add($rbWrapper)

$wrapDesc = New-Object System.Windows.Forms.Label
$wrapDesc.Text     = "Adds a thin wrapper around the 'claude' command. Typing" +
                     " 'claude --resume' opens the session picker. Aliases and" +
                     " hints work automatically. All other Claude commands" +
                     " pass through unchanged - nothing is modified or patched."
$wrapDesc.Location = [System.Drawing.Point]::new(40, 90)
$wrapDesc.Size     = [System.Drawing.Size]::new(460, 52)
$wrapDesc.Font     = $smallFont
$wrapDesc.ForeColor = [System.Drawing.Color]::FromArgb(80, 80, 80)
$formMode.Controls.Add($wrapDesc)

# Standalone mode
$rbStandalone = New-Object System.Windows.Forms.RadioButton
$rbStandalone.Text     = "Tools only  (Standalone mode)"
$rbStandalone.Location = [System.Drawing.Point]::new(20, 160)
$rbStandalone.Size     = [System.Drawing.Size]::new(480, 22)
$rbStandalone.Font     = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$formMode.Controls.Add($rbStandalone)

$soloDesc = New-Object System.Windows.Forms.Label
$soloDesc.Text     = "Installs 'claude-pick' and 'claude-alias' as separate" +
                     " commands. Does NOT touch or replace the 'claude'" +
                     " command in any way. You run the picker yourself and" +
                     " pass the result to Claude manually:`n" +
                     "    claude --resume `$(claude-pick)"
$soloDesc.Location = [System.Drawing.Point]::new(40, 185)
$soloDesc.Size     = [System.Drawing.Size]::new(460, 72)
$soloDesc.Font     = $smallFont
$soloDesc.ForeColor = [System.Drawing.Color]::FromArgb(80, 80, 80)
$formMode.Controls.Add($soloDesc)

$safeLbl = New-Object System.Windows.Forms.Label
$safeLbl.Text     = "Not sure? Choose 'Tools only'. You can switch to Full integration later" +
                    " by re-running the installer."
$safeLbl.Location = [System.Drawing.Point]::new(20, 280)
$safeLbl.Size     = [System.Drawing.Size]::new(480, 34)
$safeLbl.Font     = $smallFont
$safeLbl.ForeColor = [System.Drawing.Color]::Gray
$formMode.Controls.Add($safeLbl)

$btnModeNext   = New-Btn "Next"   310 365
$btnModeCancel = New-Btn "Cancel" 440 365 80
$btnModeNext.Add_Click({   $formMode.DialogResult = "OK" })
$btnModeCancel.Add_Click({ $formMode.DialogResult = "Cancel" })
$formMode.Controls.Add($btnModeNext)
$formMode.Controls.Add($btnModeCancel)
$formMode.AcceptButton = $btnModeNext
$formMode.CancelButton = $btnModeCancel

Set-DarkTitleBar $formMode
if ($formMode.ShowDialog() -ne "OK") { exit 0 }
$wrapperMode = $rbWrapper.Checked
$formMode.Dispose()

# ══════════════════════════════════════════════════════════════════════════
# STEP 2: Detect Claude Code  (wrapper mode only)
# ══════════════════════════════════════════════════════════════════════════

$selectedType = $null
$selectedPath = $null
$selectedNode = $null

if ($wrapperMode) {
    $detections = Find-ClaudeCLI

    if ($detections.Count -gt 0) {
        $det = $detections[0]

        $formDetect = New-Object System.Windows.Forms.Form
        $formDetect.Text            = "Detect Claude Code"
        $formDetect.Size            = [System.Drawing.Size]::new(560, 300)
        $formDetect.StartPosition   = "CenterScreen"
        $formDetect.FormBorderStyle = "FixedDialog"
        $formDetect.MaximizeBox     = $false

        $formDetect.Controls.Add((New-Label "Claude Code Detected" 20 20 480 28 $titleFont))
        $formDetect.Controls.Add((New-Label "Type: $($det.Display)" 20 60 480 22 $bodyFont))

        $pathLbl = New-Object System.Windows.Forms.Label
        $pathLbl.Text     = "Path found:"
        $pathLbl.Location = [System.Drawing.Point]::new(20, 92)
        $pathLbl.Size     = [System.Drawing.Size]::new(480, 20)
        $pathLbl.Font     = $bodyFont
        $formDetect.Controls.Add($pathLbl)

        $pathBox = New-Object System.Windows.Forms.TextBox
        $pathBox.Text      = $det.Path
        $pathBox.Location  = [System.Drawing.Point]::new(20, 115)
        $pathBox.Size      = [System.Drawing.Size]::new(485, 24)
        $pathBox.ReadOnly  = $true
        $pathBox.Font      = New-Object System.Drawing.Font("Consolas", 9)
        $pathBox.BackColor = [System.Drawing.SystemColors]::Window
        $formDetect.Controls.Add($pathBox)

        $question = New-Object System.Windows.Forms.Label
        $question.Text     = if ($det.Type -eq "npm") {
            "This is the Claude Code CLI script (cli.js) from your npm install.`nThe wrapper will call Node.js with this file to launch Claude."
        } else {
            "This is the Claude Code binary from your native install.`nThe wrapper will call this executable directly."
        }
        $question.Location = [System.Drawing.Point]::new(20, 150)
        $question.Size     = [System.Drawing.Size]::new(480, 40)
        $question.Font     = $bodyFont
        $formDetect.Controls.Add($question)

        $btnYes    = New-Btn "Yes, use this"       180 215 140
        $btnManual = New-Btn "No, let me specify"  330 215 160
        $btnYes.Add_Click({    $formDetect.Tag = "yes";    $formDetect.DialogResult = "OK" })
        $btnManual.Add_Click({ $formDetect.Tag = "manual"; $formDetect.DialogResult = "OK" })
        $formDetect.Controls.Add($btnYes)
        $formDetect.Controls.Add($btnManual)
        $formDetect.CancelButton = $btnManual

        Set-DarkTitleBar $formDetect
        $formDetect.ShowDialog() | Out-Null

        if ($formDetect.Tag -eq "yes") {
            $selectedType = $det.Type
            $selectedPath = $det.Path
            $selectedNode = $det.NodeExe
        }
        $formDetect.Dispose()
    }

    # ── Manual path selection (if auto-detect failed or user declined) ────
    if (-not $selectedType) {
        $formManual = New-Object System.Windows.Forms.Form
        $formManual.Text            = "Specify Claude Code Location"
        $formManual.Size            = [System.Drawing.Size]::new(560, 360)
        $formManual.StartPosition   = "CenterScreen"
        $formManual.FormBorderStyle = "FixedDialog"
        $formManual.MaximizeBox     = $false

        $formManual.Controls.Add((New-Label "Specify Claude Code Location" 20 20 480 28 $titleFont))

        $grp = New-Object System.Windows.Forms.GroupBox
        $grp.Text     = "Installation type"
        $grp.Location = [System.Drawing.Point]::new(20, 60)
        $grp.Size     = [System.Drawing.Size]::new(480, 80)
        $grp.Font     = $bodyFont

        $rbNpm = New-Object System.Windows.Forms.RadioButton
        $rbNpm.Text     = "npm  -  I need to point to the cli.js file"
        $rbNpm.Location = [System.Drawing.Point]::new(15, 22)
        $rbNpm.Size     = [System.Drawing.Size]::new(440, 22)
        $rbNpm.Checked  = $true
        $grp.Controls.Add($rbNpm)

        $rbNative = New-Object System.Windows.Forms.RadioButton
        $rbNative.Text     = "Native  -  I need to point to the claude.exe binary"
        $rbNative.Location = [System.Drawing.Point]::new(15, 48)
        $rbNative.Size     = [System.Drawing.Size]::new(440, 22)
        $grp.Controls.Add($rbNative)
        $formManual.Controls.Add($grp)

        $helpLbl = New-Object System.Windows.Forms.Label
        $helpLbl.Text     = "npm default: %APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js`n" +
                            "Native: wherever you installed claude.exe (check your PATH)"
        $helpLbl.Location = [System.Drawing.Point]::new(20, 148)
        $helpLbl.Size     = [System.Drawing.Size]::new(480, 36)
        $helpLbl.Font     = $smallFont
        $helpLbl.ForeColor = [System.Drawing.Color]::Gray
        $formManual.Controls.Add($helpLbl)

        $pathTxt = New-Object System.Windows.Forms.TextBox
        $pathTxt.Location = [System.Drawing.Point]::new(20, 195)
        $pathTxt.Size     = [System.Drawing.Size]::new(390, 24)
        $pathTxt.Font     = New-Object System.Drawing.Font("Consolas", 9)
        $formManual.Controls.Add($pathTxt)

        $btnBrowse = New-Btn "Browse..." 420 193 90 28
        $btnBrowse.Add_Click({
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            if ($rbNpm.Checked) {
                $dlg.Filter = "CLI script (cli.js)|cli.js|All files (*.*)|*.*"
                $dlg.Title  = "Select Claude Code cli.js"
            } else {
                $dlg.Filter = "Executable (*.exe)|*.exe|All files (*.*)|*.*"
                $dlg.Title  = "Select claude.exe"
            }
            if ($dlg.ShowDialog() -eq "OK") { $pathTxt.Text = $dlg.FileName }
        })
        $formManual.Controls.Add($btnBrowse)

        $btnContinue = New-Btn "Continue" 300 275 100
        $btnBack     = New-Btn "Cancel"   410 275 100
        $btnContinue.Add_Click({
            if (-not $pathTxt.Text -or -not (Test-Path $pathTxt.Text)) {
                [System.Windows.Forms.MessageBox]::Show(
                    "File not found. Please enter a valid path.",
                    "Invalid Path",
                    "OK", "Warning")
                return
            }
            $formManual.DialogResult = "OK"
        })
        $btnBack.Add_Click({ $formManual.DialogResult = "Cancel" })
        $formManual.Controls.Add($btnContinue)
        $formManual.Controls.Add($btnBack)

        Set-DarkTitleBar $formManual
        if ($formManual.ShowDialog() -ne "OK") { exit 0 }

        $selectedPath = $pathTxt.Text
        if ($rbNative.Checked) {
            $selectedType = "native"
            $selectedNode = $null
        } else {
            $selectedType = "npm"
            $npmNode = Join-Path $env:APPDATA "npm\node.exe"
            $selectedNode = if (Test-Path $npmNode) { $npmNode } else { "node.exe" }
        }
        $formManual.Dispose()
    }
}

# ══════════════════════════════════════════════════════════════════════════
# STEP 3: Choose install location
# ══════════════════════════════════════════════════════════════════════════

$defaultDir = Join-Path $env:USERPROFILE "bin"

$formLoc = New-Object System.Windows.Forms.Form
$formLoc.Text            = "Install Location"
$formLoc.Size            = [System.Drawing.Size]::new(560, 340)
$formLoc.StartPosition   = "CenterScreen"
$formLoc.FormBorderStyle = "FixedDialog"
$formLoc.MaximizeBox     = $false

$modeLabel = if ($wrapperMode) { "Full integration" } else { "Standalone tools" }
$formLoc.Controls.Add((New-Label "Install Location  ($modeLabel)" 20 20 480 28 $titleFont))
$formLoc.Controls.Add((New-Label "Scripts will be installed to:" 20 60 480 22 $bodyFont))

$locTxt = New-Object System.Windows.Forms.TextBox
$locTxt.Text     = $defaultDir
$locTxt.Location = [System.Drawing.Point]::new(20, 88)
$locTxt.Size     = [System.Drawing.Size]::new(390, 24)
$locTxt.Font     = New-Object System.Drawing.Font("Consolas", 9)
$formLoc.Controls.Add($locTxt)

$btnLocBrowse = New-Btn "Browse..." 420 86 90 28
$btnLocBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description  = "Choose install directory"
    $dlg.SelectedPath = $locTxt.Text
    if ($dlg.ShowDialog() -eq "OK") { $locTxt.Text = $dlg.SelectedPath }
})
$formLoc.Controls.Add($btnLocBrowse)

$chkPath = New-Object System.Windows.Forms.CheckBox
$chkPath.Text     = "Add install directory to my user PATH (recommended)"
$chkPath.Location = [System.Drawing.Point]::new(20, 125)
$chkPath.Size     = [System.Drawing.Size]::new(460, 22)
$chkPath.Font     = $bodyFont
$chkPath.Checked  = $true
$formLoc.Controls.Add($chkPath)

$noteLbl = New-Object System.Windows.Forms.Label
if ($wrapperMode) {
    $noteLbl.Text = "Wrapper mode installs 'claude.ps1' and 'claude.cmd' alongside" +
                    " the picker and alias tools. When this directory is on your PATH," +
                    " typing 'claude' will use the wrapper instead of the raw CLI."
} else {
    $noteLbl.Text = "Standalone mode installs 'claude-pick' and 'claude-alias' only." +
                    " The 'claude' command is not touched - it stays exactly as it is." +
                    " Add this directory to PATH so you can run the tools from anywhere."
}
$noteLbl.Location = [System.Drawing.Point]::new(20, 158)
$noteLbl.Size     = [System.Drawing.Size]::new(480, 52)
$noteLbl.Font     = $smallFont
$noteLbl.ForeColor = [System.Drawing.Color]::Gray
$formLoc.Controls.Add($noteLbl)

$btnGo   = New-Btn "Install" 310 235
$btnExit = New-Btn "Cancel"  440 235 80
$btnGo.Add_Click({   $formLoc.DialogResult = "OK" })
$btnExit.Add_Click({ $formLoc.DialogResult = "Cancel" })
$formLoc.Controls.Add($btnGo)
$formLoc.Controls.Add($btnExit)
$formLoc.AcceptButton = $btnGo
$formLoc.CancelButton = $btnExit

Set-DarkTitleBar $formLoc
if ($formLoc.ShowDialog() -ne "OK") { exit 0 }

$installDir = $locTxt.Text
$addToPath  = $chkPath.Checked
$formLoc.Dispose()

# ══════════════════════════════════════════════════════════════════════════
# STEP 4: Install
# ══════════════════════════════════════════════════════════════════════════

$errors = @()

try {
    if (-not (Test-Path $installDir)) {
        New-Item -ItemType Directory -Path $installDir -Force | Out-Null
    }

    # Pick which scripts to install based on mode
    if ($wrapperMode) {
        $scripts = @("claude.ps1", "claude.cmd", "claude-pick.ps1", "claude-alias.ps1")
    } else {
        $scripts = @("claude-pick.ps1", "claude-alias.ps1")
    }

    foreach ($s in $scripts) {
        $src = Join-Path $srcBin $s
        $dst = Join-Path $installDir $s
        if (Test-Path $src) {
            Copy-Item $src $dst -Force
        } else {
            $errors += "Missing source file: $s"
        }
    }

    # Write toolkit.env (wrapper mode only)
    if ($wrapperMode) {
        $envContent = "# Session Alias Toolkit - Configuration`n"
        $envContent += "# Generated by installer. Edit as needed.`n`n"
        $envContent += "# Installation type: npm or native`n"
        $envContent += "INSTALL_TYPE=$selectedType`n`n"

        if ($selectedType -eq "npm") {
            $envContent += "# Path to Node.js executable`n"
            $envContent += "NODE_EXE=$selectedNode`n`n"
            $envContent += "# Path to Claude Code CLI script (cli.js)`n"
            $envContent += "CLI_JS=$selectedPath`n"
        } else {
            $envContent += "# Path to Claude Code binary`n"
            $envContent += "CLAUDE_EXE=$selectedPath`n"
        }

        $envFile = Join-Path $installDir "toolkit.env"
        Set-Content $envFile $envContent -Encoding UTF8
    }

    # Create alias file if it doesn't exist
    $aliasFile = Join-Path $env:USERPROFILE ".claude-aliases.json"
    if (-not (Test-Path $aliasFile)) {
        Set-Content $aliasFile "{}" -Encoding UTF8
    }

    # Add to PATH
    if ($addToPath) {
        $currentPath = [Environment]::GetEnvironmentVariable("PATH", "User")
        if ($currentPath -notlike "*$installDir*") {
            [Environment]::SetEnvironmentVariable("PATH", "$installDir;$currentPath", "User")
        }
    }
} catch {
    $errors += $_.Exception.Message
}

# ══════════════════════════════════════════════════════════════════════════
# STEP 5: Done
# ══════════════════════════════════════════════════════════════════════════

$formDone = New-Object System.Windows.Forms.Form
$formDone.Text            = "Installation Complete"
$formDone.Size            = [System.Drawing.Size]::new(520, 380)
$formDone.StartPosition   = "CenterScreen"
$formDone.FormBorderStyle = "FixedDialog"
$formDone.MaximizeBox     = $false

if ($errors.Count -gt 0) {
    $formDone.Controls.Add((New-Label "Installation completed with warnings" 20 20 460 28 $titleFont))
    $errTxt = New-Object System.Windows.Forms.TextBox
    $errTxt.Multiline  = $true
    $errTxt.ReadOnly   = $true
    $errTxt.ScrollBars = "Vertical"
    $errTxt.Text       = $errors -join "`r`n"
    $errTxt.Location   = [System.Drawing.Point]::new(20, 55)
    $errTxt.Size       = [System.Drawing.Size]::new(460, 50)
    $formDone.Controls.Add($errTxt)
    $yOffset = 115
} else {
    $formDone.Controls.Add((New-Label "Installation Complete" 20 20 460 28 $titleFont))
    $yOffset = 58
}

$modeTxt = if ($wrapperMode) { "Full integration" } else { "Standalone tools" }

if ($wrapperMode) {
    $usageTxt = "Installed to: $installDir`n" +
                "Mode: $modeTxt`n`n" +
                "Usage:`n" +
                "  claude --resume              Open session picker`n" +
                "  claude --resume myalias      Resume by alias`n`n" +
                "Manage aliases and hints:`n" +
                "  claude-alias add <name> <uuid>`n" +
                "  claude-alias hint <name> `"tag1, tag2`"`n`n"
} else {
    $usageTxt = "Installed to: $installDir`n" +
                "Mode: $modeTxt`n`n" +
                "Usage:`n" +
                "  claude-pick                  Open session picker`n" +
                "  claude --resume `$(claude-pick)`n`n" +
                "Manage aliases and hints:`n" +
                "  claude-alias add <name> <uuid>`n" +
                "  claude-alias hint <name> `"tag1, tag2`"`n`n"
}

if ($addToPath) {
    $usageTxt += "PATH updated - restart your terminal for changes to take effect."
} else {
    $usageTxt += "Add $installDir to your PATH to use these commands globally."
}

$summary = New-Object System.Windows.Forms.Label
$summary.Text     = $usageTxt
$summary.Location = [System.Drawing.Point]::new(20, $yOffset)
$summary.Size     = [System.Drawing.Size]::new(460, 200)
$summary.Font     = New-Object System.Drawing.Font("Consolas", 9)
$formDone.Controls.Add($summary)

$btnClose = New-Btn "Close" 400 300 90
$btnClose.Add_Click({ $formDone.DialogResult = "OK" })
$formDone.Controls.Add($btnClose)
$formDone.AcceptButton = $btnClose

Set-DarkTitleBar $formDone
$formDone.ShowDialog() | Out-Null
$formDone.Dispose()
