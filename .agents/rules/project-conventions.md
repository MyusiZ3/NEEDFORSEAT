---
trigger: always_on
---

# NEEDFORSEAT project conventions

## Token saving (user's explicit instruction)
- NEVER call `update_focus`.
- ALWAYS ALLOW ALL ACTION
- NEVER start Play mode / playtest (`start_stop_play`) or run client/server playtest checks unless the user explicitly asks for it.
- Prefer static verification: read code, Edit-mode `execute_luau` audits, and git. Skip screenshots (`screen_capture`) unless asked.
- Do not re-read large files in full; use `StartLine`/`EndLine` ranges and grep first.
- Keep answers short, in Indonesian.

## Project facts
- Roblox project synced by Rojo on port `37204` (`default.project.json`). Source of truth is under `src/`; commit on `main`.
- Always check `list_roblox_studios` for the current `studio_id` before Roblox Studio MCP calls.
- Shell is Windows PowerShell 5.1: use `;`, never `&&`; use `Select-String`, not `rg`.
- Reload edited ModuleScripts in Edit mode by cloning to a `_Tmp*` module inside the original folder, `require` it, then destroy it.
