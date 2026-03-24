# Session Alias Toolkit for Claude Code

Name your Claude Code sessions, browse them visually, and resume them without memorizing UUIDs.

## What is this?

Every Claude Code conversation is a **session**. Each session has a **UUID** — a long string like `3298c00f-d71d-4281-bee8-982a74b1c61c`. To resume a session, you'd normally type all of that. This toolkit lets you do this instead:

```
claude --resume myproject
```

Or just this, which opens a visual picker:

```
claude --resume
```

![Picker screenshot placeholder]

**What you get:**
- **Aliases** — Give sessions friendly names like `myproject` or `website`
- **Session Picker** — Arrow-key menu to browse and resume sessions
- **Context Hints** — Auto-generated keyword tags so you can tell sessions apart

---

## Install (2 steps)

### Step 1: Download

Go to [Releases](https://github.com/albazzaztariq/Session-Alias-Toolkit-Claude-Code/releases) and download the latest `.zip`. Extract it anywhere.

### Step 2: Run the installer

Double-click **`install.exe`** and follow the prompts.

That's it. Restart your terminal and you're ready.

> **Alternative (no exe):** Open PowerShell in the extracted folder and run:
> ```
> powershell -ExecutionPolicy Bypass -File install.ps1
> ```
> This does the same thing. If you're in cmd instead of PowerShell:
> ```
> powershell -ExecutionPolicy Bypass -File install.ps1
> ```
> (Same command — cmd will launch PowerShell to run it.)

### What the installer asks

1. **Install mode** — "Full integration" wraps the `claude` command so everything works automatically. "Tools only" installs the picker and alias tools separately without touching `claude`. Pick Full unless you're cautious.
2. **Claude Code location** — It auto-detects this. Just confirm.
3. **Install directory** — Default is `%USERPROFILE%\bin`. It offers to add this to your PATH.

---

## How to use it

### Browse and resume sessions

```
claude --resume
```

This opens the session picker. Use arrow keys, press Enter to resume.

### Resume by name

```
claude --resume myproject
```

Resumes the session you aliased as `myproject`.

### Resume by UUID (still works)

```
claude --resume 3298c00f-d71d-4281-bee8-982a74b1c61c
```

---

## Aliasing sessions

### The easy way (just tell Claude)

While you're in a session, just say:

> "alias this session myproject"

Claude will create the alias for you. (Requires adding a snippet to your CLAUDE.md — see [Setting up the "tell Claude" workflow](#setting-up-the-tell-claude-workflow) below.)

### The manual way

```
claude-alias add myproject 3298c00f-d71d-4281-bee8-982a74b1c61c
```

To find a session's UUID, run `claude --resume` — the picker shows every session's full UUID.

Other commands:

```
claude-alias list              # Show all aliases
claude-alias remove myproject  # Delete an alias
```

---

## Context hints

Hints are short keyword tags that appear in the picker next to each session. They're auto-generated from the conversation content so you can tell sessions apart at a glance.

Hints generate automatically the first time you open the picker. They regenerate when a session is updated.

You can also set them manually:

```
claude-alias hint myproject "Dashboard, API, Auth"
```

Manual hints are preserved — auto-generation won't overwrite them.

---

## Setting up the "tell Claude" workflow

To alias sessions by just talking to Claude (instead of running commands), add the following to your `CLAUDE.md` file (either in your project root or `~/.claude/CLAUDE.md` for global):

```markdown
## Session Aliases

When the user wants to name/rename the current session (phrases like "alias this session X",
"call this session X", "name this session X"):

1. Find the current session UUID: look for the most recently modified `.jsonl` file
   in the project's `.claude/projects/` subfolder
2. Run: `claude-alias add X <session-uuid>`
3. Confirm: "Added alias 'X' for this session. Resume with: claude --resume X"

To add context hints:
1. Run: `claude-alias hint <uuid-or-alias> "keyword1, keyword2"`

Available commands:
- `claude-alias add <name> <uuid>` — Create alias
- `claude-alias remove <name>` — Remove alias
- `claude-alias list` — List all aliases
- `claude-alias hint <target> "tags"` — Set hints
- `claude-alias hint` — List all hints
```

Once that's in your CLAUDE.md, you can just say "alias this session dashboard" and Claude handles the rest.

---

## Session picker keys

| Key | Action |
|-----|--------|
| Up/Down | Navigate the list |
| Enter | Select and resume |
| D | Delete session (asks for confirmation) |
| Esc | Cancel |

---

## What are session files?

Session files (`.jsonl` files in `~/.claude/projects/`) are **context**. When you resume a session, Claude Code loads the entire conversation history from that file. This is how Claude "remembers" what you were working on — it re-reads the prior conversation. This toolkit helps you manage and navigate those context files.

A **UUID** (Universally Unique Identifier) is the random-looking string of letters, numbers, and dashes that identifies each session — like `3298c00f-d71d-4281-bee8-982a74b1c61c`. They're unique but impossible to remember, which is why this toolkit exists.

---

## Requirements

- Windows 10/11
- PowerShell 5.1+ (pre-installed on Windows 10/11)
- Claude Code (npm or native install)

## License

MIT
