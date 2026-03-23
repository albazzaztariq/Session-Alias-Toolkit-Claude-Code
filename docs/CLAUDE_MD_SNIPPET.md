# CLAUDE.md Snippet for Session Aliasing

Copy the block below into your `CLAUDE.md` file (or `~/.claude/CLAUDE.md` for global). This tells Claude how to alias sessions when you ask.

---

## Session Aliases

When the user wants to name/rename the current session (phrases like "rename this session X", "call this session X", "name this session X", "alias this X", etc.):

1. Find the current session UUID: look for the most recently modified `.jsonl` file in the project's `.claude/projects/` subfolder
2. Run: `claude-alias add X <session-uuid>`
3. Confirm to the user: "Added alias 'X' for this session. You can resume it with: claude --resume X"

To add context hints to a session:
1. Run: `claude-alias hint <session-uuid-or-alias> "keyword1, keyword2, keyword3"`
2. Confirm to the user what hints were set

Available alias commands:
- `claude-alias add <name> <uuid>` — Create an alias
- `claude-alias remove <name>` — Remove an alias
- `claude-alias list` — List all aliases
- `claude-alias hint <name-or-uuid> "tags"` — Set context hint keywords
- `claude-alias hint` — List all hints for current project
