#!/usr/bin/env bash
set -euo pipefail

if ! command -v npm >/dev/null 2>&1; then
  echo "npm is required to install Codex CLI. Ensure the Node feature is enabled."
  exit 1
fi

npm install -g @openai/codex

echo "Codex CLI installed: $(codex --version || true)"
