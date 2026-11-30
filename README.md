# claude-desktop-send

A lightweight, **fail-closed** macOS CLI and Agent Skill to safely send messages to the official **Claude Desktop / Claude Code Desktop** app (`Claude.app`) as the local user — **without touching OAuth tokens, cookies, or private Anthropic APIs**.

## Why this exists

1. **Account-safe by design**: Unlike unofficial harnesses that extract or replay consumer OAuth tokens (which violate Anthropic ToS and trigger account bans), `claude-desktop-send` operates strictly through macOS Accessibility + System Events (`Cmd+V` + `Return`) or official `claude://` deep links. 100% of network traffic is emitted natively by the official `Claude.app`.
2. **Fail-closed session targeting**: Claude Desktop is a single-window Electron app whose macOS window title is always `"Claude"`. Naive AppleScript tools blindly paste into whichever session happens to be open, causing cross-agent messages to land in the wrong conversation. `claude-desktop-send` enables `AXManualAccessibility` on `Claude.app` to:
   - Read the exact active session title from `AXWebArea`
   - List and switch sidebar sessions (`AXLink`) by title
   - **Refuse to send** if no target is specified (`exit 2`), no session matches (`exit 10`), multiple sessions match ambiguously (`exit 11`), or post-switch verification fails (`exit 13`)
   - Explicitly focus the prompt composer (`AXTextArea`) before pasting
3. **Ergonomic & non-destructive**:
   - Preserves and restores your clipboard (supports UTF-8, CJK, and multi-line text cleanly)
   - Restores your previous frontmost application after sending
   - Serializes concurrent calls with `fcntl.flock` and enforces a built-in 5-second cooldown (`--min-interval`) to prevent accidental loop spam

## Requirements

- macOS with [Claude Desktop](https://claude.ai/download) (`com.anthropic.claudefordesktop`)
- Python 3.9+ (built-in macOS `python3` works)
- Xcode Command Line Tools (`swiftc`) for compiling `src/ax_helper.swift` (zero external dependencies)
- macOS **Accessibility** permission granted to the terminal or host app running the command

## Installation

```bash
git clone https://github.com/B1lli/claude-desktop-send.git
cd claude-desktop-send
./install.sh
```

To also install the bundled Agent Skill (e.g., for Antigravity under `~/.gemini/config/skills/claude-desktop-send`):

```bash
./install.sh --with-skill
# Or specify a custom skills directory:
./install.sh --with-skill ~/.agents/skills/claude-desktop-send
```

Make sure `~/.local/bin` is in your `PATH`, then verify permissions:

```bash
claude-desktop-send --check
```

If Accessibility permission is not yet granted:

```bash
open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'
```

## Usage

### Inspect sessions

```bash
# Check Claude.app & Accessibility status
claude-desktop-send --check

# Print the currently active session title
claude-desktop-send --show-current

# List visible sidebar sessions (* marks active)
claude-desktop-send --list-sessions
```

### Send messages (explicit target required)

```bash
# Switch to a specific session (by unique title substring), verify, and send
claude-desktop-send --session "Backend Refactor" "Tests are green, ready for review."

# Require an exact title match
claude-desktop-send --session "Backend Refactor" --exact-session "Proceed to step 2."

# Dry-run: switch, verify, focus composer, and paste WITHOUT pressing Return
claude-desktop-send --session "Backend Refactor" --dry-run "Draft message"

# Start a new session (Cmd+N) and send
claude-desktop-send --new "Summarize git diff in this repo"

# Explicitly send to whichever session is currently open
claude-desktop-send --current "Continue"

# Multi-line message via stdin or file
cat <<'EOF' | claude-desktop-send --session "Backend Refactor" -
Line 1
Line 2
EOF

claude-desktop-send --session "Backend Refactor" --file ./prompt.txt

# Open a new Code session for a local folder via official deep link (prefills only)
claude-desktop-send --new-code-dir /path/to/repo "Inspect failing unit tests"
```

### Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success |
| `2` | Invalid arguments, missing target flag, or cooldown active |
| `3` | macOS Accessibility permission not granted |
| `4` | `Claude.app` is not running |
| `10` | `--session` matched no visible sidebar session (aborted) |
| `11` | `--session` matched multiple sessions ambiguously (aborted) |
| `13` | Active session verification failed after switch (aborted) |

## Safety & Responsible Use

- This tool never accesses Anthropic credentials, OAuth tokens, cookies, or undocumented IPC endpoints.
- Please use it at normal, human-paced frequency for personal productivity and agent handoffs — do not use it for unattended high-frequency loops or automated mass-messaging that violates Anthropic's Terms of Service.

## License

[MIT](LICENSE)
