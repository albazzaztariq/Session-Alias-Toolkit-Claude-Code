# Installation Guide

## Quick Install (Recommended)

Double-click `install.exe` and follow the prompts.

## Running the installer from the command line

### PowerShell

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Note: Typing `.\install.ps1` alone may open it in a text editor instead of running it. Always use the full `powershell -ExecutionPolicy Bypass -File` prefix.

### CMD

CMD cannot run `.ps1` scripts directly. Use this:

```cmd
powershell -ExecutionPolicy Bypass -File install.ps1
```

### Right-click

Right-click `install.ps1` > "Run with PowerShell". This may not work if your system's execution policy blocks unsigned scripts.

## What the installer does

1. **Welcome** - Overview of what gets installed.
2. **Mode selection** - Choose between:
   - **Full integration (Wrapper mode)** - Wraps the `claude` command. `claude --resume` triggers the picker and aliases automatically.
   - **Tools only (Standalone mode)** - Installs `claude-pick` and `claude-alias` as separate commands. Does not touch `claude` at all.
3. **CLI detection** (wrapper mode only) - Auto-detects your Claude Code install (npm or native binary). Shows the path and asks you to confirm. If detection fails or is wrong, you can browse to the correct file manually.
4. **Install location** - Default: `%USERPROFILE%\bin`. Option to add the directory to your user PATH.
5. **Done** - Summary of what was installed with usage examples.

## After installation

1. **Restart your terminal** for PATH changes to take effect.
2. **Add the CLAUDE.md snippet** (optional but recommended) - Copy the contents of `docs/CLAUDE_MD_SNIPPET.md` into your project's `CLAUDE.md` or `~/.claude/CLAUDE.md`. This lets you alias sessions by just telling Claude "alias this session X" instead of running commands manually.

## Manual installation

If you prefer not to use the installer:

1. Copy everything from `bin/` to a directory on your PATH (e.g., `%USERPROFILE%\bin`)
2. Copy `toolkit.env.example` to `toolkit.env` in the same directory, fill in your Claude Code path
3. Optionally add the directory to your PATH

## Uninstalling

Delete the installed scripts from your install directory:
- `claude.ps1`, `claude.cmd` (wrapper mode only)
- `claude-pick.ps1`, `claude-alias.ps1`
- `toolkit.env`

Remove the directory from your PATH if you added it. The alias file (`~/.claude-aliases.json`) and hint files can be left in place or deleted.
