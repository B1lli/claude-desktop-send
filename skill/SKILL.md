---
name: claude-desktop-send
description: >-
  Send messages safely to the local macOS Claude Desktop / Claude Code Desktop app as the local user
  with fail-closed session targeting via macOS Accessibility (AXManualAccessibility + clipboard paste
  + Return) or official claude:// deep links. Use when the user asks to send a message back to a
  specific Claude Code Desktop session, start a new Claude Desktop session with a prompt, or hand off
  instructions to an open Claude Desktop window without touching OAuth tokens or private APIs.
---

# Claude Desktop Send

The safest, zero-ban-risk way to send messages to the official local macOS `Claude.app` using `claude-desktop-send`:

- **Safest / Zero Ban Risk**: Never touches OAuth tokens, session cookies, private APIs, or internal Electron IPC — 100% of network traffic is emitted natively by `Claude.app`.
- **Fail-Closed Session Routing**: Uses macOS `AXManualAccessibility` to switch sidebar sessions, verify the active `AXWebArea` title, refuse ambiguous/missing matches, and focus the prompt composer `AXTextArea` before pasting.
- **Non-Destructive**: Serialized with `fcntl.flock`, 5s anti-spam cooldown, automatic clipboard and frontmost-app restoration, zero writes to `~/.claude/` or workspaces.

## Hard Rules (Fail-Closed Routing)

1. **Always specify an explicit target**:
   - Use `--session "<unique title substring>"` (or `--exact-session`) when sending to an existing session.
   - Use `--new` to start a fresh session (`Cmd+N`).
   - Only use `--current` when the user explicitly asks to send to whichever session is currently open.
   - Calling `claude-desktop-send "msg"` without a target flag fails closed (`exit 2`) to prevent misrouting messages to the wrong session.
2. **Never guess ambiguous session names**:
   - Run `claude-desktop-send --list-sessions` first if you are unsure of the exact sidebar title.
   - If `--session` matches 0 sessions (`exit 10`) or multiple sessions (`exit 11`), `claude-desktop-send` aborts without pasting or sending. Pick a more specific substring and retry.
3. **Safety & compliance**:
   - Zero OAuth token / cookie / private API usage — all network traffic is emitted natively by `Claude.app`.
   - Built-in 5s cooldown (`--min-interval`) and file lock serialize sends and prevent loop spam. Keep usage human-paced.
   - Preserves and restores clipboard and previous frontmost app automatically.

## Prerequisites

Verify `Claude.app` is running and macOS Accessibility permission is granted:

```bash
claude-desktop-send --check
```

If Accessibility permission is missing:

```bash
open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'
```

## Quick Commands

1. **List visible sidebar sessions (marks active with `*`)**:
   ```bash
   claude-desktop-send --list-sessions
   ```
2. **Send to a specific session (switches, verifies `AXWebArea` title, focuses composer, then sends)**:
   ```bash
   claude-desktop-send --session "My Target Session" "Please check the latest test run."
   ```
3. **Dry-run (switch + focus + paste without pressing Return)**:
   ```bash
   claude-desktop-send --session "My Target Session" --dry-run "Draft message"
   ```
4. **Start a new session (`Cmd+N`) and send**:
   ```bash
   claude-desktop-send --new "Hello!"
   ```
5. **Multi-line message via stdin or file**:
   ```bash
   cat <<'EOF' | claude-desktop-send --session "My Target Session" -
   Line 1
   Line 2
   EOF

   claude-desktop-send --session "My Target Session" --file /path/to/prompt.txt
   ```
6. **Open a new Code session for a local repo via official deep link (prefills only)**:
   ```bash
   claude-desktop-send --new-code-dir /path/to/repo "Investigate failing tests"
   ```
