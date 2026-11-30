#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="${HOME}/.local/bin"
CACHE_DIR="${HOME}/.cache/claude-desktop-send"

mkdir -p "${BIN_DIR}" "${CACHE_DIR}"

echo "[1/3] Compiling macOS Accessibility helper (src/ax_helper.swift)..."
swiftc -O "${REPO_DIR}/src/ax_helper.swift" -o "${CACHE_DIR}/ax_helper"

echo "[2/3] Linking CLI to ${BIN_DIR}/claude-desktop-send..."
chmod +x "${REPO_DIR}/bin/claude-desktop-send"
ln -sf "${REPO_DIR}/bin/claude-desktop-send" "${BIN_DIR}/claude-desktop-send"

if [[ "${1:-}" == "--with-skill" ]]; then
  SKILL_DIR="${2:-${HOME}/.gemini/config/skills/claude-desktop-send}"
  echo "[3/3] Installing Agent Skill to ${SKILL_DIR}..."
  mkdir -p "${SKILL_DIR}"
  ln -sf "${REPO_DIR}/skill/SKILL.md" "${SKILL_DIR}/SKILL.md"
else
  echo "[3/3] Skipping Agent Skill install (pass --with-skill [target_dir] to install)."
fi

echo ""
echo "Done! Run 'claude-desktop-send --check' to verify macOS Accessibility permission."
