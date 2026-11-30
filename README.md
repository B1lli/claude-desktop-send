# claude-desktop-send

**The safest, zero-ban-risk way to send messages to macOS Claude Desktop / Claude Code Desktop as the local user — with fail-closed session targeting.**

Available as both a standalone macOS CLI and an Agent Skill (`SKILL.md`).

---

## Core Advantages

### 1. Safest Architecture — Zero OAuth / Protocol Ban Risk
Anthropic actively detects and bans third-party harnesses that extract consumer OAuth tokens (`user:sessions:claude_code`), replay `claude.ai` session cookies, or spoof `claude-cli` headers.

`claude-desktop-send` **never touches credentials, tokens, cookies, private APIs, or internal Electron IPC**. Every message is delivered via standard macOS Accessibility + System Events (`Cmd+V` + `Return`) or official `claude://` deep links. From Anthropic's servers, 100% of network traffic is emitted natively by the official `Claude.app` — completely indistinguishable from you manually pasting and pressing Enter.

### 2. Fail-Closed Session Targeting — Never Misroute to the Wrong Session
Claude Desktop is a single-window Electron app whose macOS window title is always `"Claude"`. Naive AppleScript wrappers blindly paste into whichever session happens to be in the foreground — causing multi-agent handoffs to land in the wrong conversation.

`claude-desktop-send` enables standard macOS `AXManualAccessibility` on `Claude.app` to:
- Read the exact active session title from `AXWebArea`
- List and click sidebar sessions (`AXLink`) by title
- **Fail closed before pasting**: refuses to send if no target is given (`exit 2`), no session matches (`exit 10`), multiple sessions match ambiguously (`exit 11`), or post-switch verification fails (`exit 13`)
- Explicitly focus the prompt composer (`AXTextArea`) right before pasting

### 3. Built-in Concurrency & Anti-Spam Protection
- **File lock (`fcntl.flock`)** serializes concurrent agent calls so two scripts never race on clipboard or session switching.
- **Built-in 5-second cooldown (`--min-interval`)** protects against accidental infinite loops hammering your account.
- **Zero footprint**: never writes to `~/.claude/` or your project workspace.

### 4. Non-Destructive & Zero Dependencies
- **Clipboard & focus preservation**: backs up your clipboard, pastes UTF-8 / CJK / multi-line text cleanly, restores your original clipboard, and switches back to your previous app.
- **Zero external dependencies**: built purely on macOS `python3` + a tiny native Swift Accessibility helper (`swiftc`, ~40ms runtime). No Node, no pip packages, no background daemon.

---

## Comparison with Other Approaches

| Approach | Account Ban Risk | Session Targeting | Focuses Composer | Zero Credentials / IPC Touch |
| --- | --- | --- | --- | --- |
| **OAuth token / Cookie replay harnesses** | **High** (violates ToS, active bans) | Custom | N/A | No |
| **Unofficial Electron / stdio IPC injection** | **Medium–High** (breaks on updates) | Fragile | N/A | No |
| **Naive AppleScript (`activate` + `Cmd+V`)** | Low | **None** (misroutes easily) | No | Yes |
| **`claude-desktop-send` (this repo)** | **Safest (Zero protocol footprint)** | **Fail-closed (`--session`)** | **Yes (`AXTextArea`)** | **Yes** |

---

## Requirements

- macOS with [Claude Desktop](https://claude.ai/download) (`com.anthropic.claudefordesktop`)
- Python 3.9+ (built-in macOS `python3` works)
- Xcode Command Line Tools (`swiftc`) for compiling `src/ax_helper.swift`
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

Ensure `~/.local/bin` is in your `PATH`, then verify permissions:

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

## Responsible Use

Keep usage at normal, human-paced frequency for personal productivity and agent handoffs. Do not use it for unattended 24/7 spam loops or automated mass-messaging.

## License

[MIT](LICENSE)
