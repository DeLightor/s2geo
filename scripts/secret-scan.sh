#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
set -euo pipefail

MODE="${1:---working-tree}"
REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "$REPO_ROOT"

FAIL=0

check_patterns() {
  local label="$1"
  shift
  local pattern="$1"
  shift
  local hits
  # Exclude this scanner script itself from literal pattern self-matches.
  if [ "$MODE" = "--pre-push" ]; then
    hits="$(git grep -nI -E "$pattern" -- . ':!scripts/secret-scan.sh' || true)"
  else
    hits="$(git grep -nI -E "$pattern" -- . ':!scripts/secret-scan.sh' || true)"
  fi
  if [ -n "$hits" ]; then
    echo "[FAIL] $label detected:"
    echo "$hits"
    FAIL=1
  fi
}

echo "=== Running secret & hygiene scan ($MODE) ==="

# 1. Local absolute machine paths & private workspace references
check_patterns "Local macOS /Users/ path" '/Users/[A-Za-z0-9._-]+'
check_patterns "Private host / remote alias" 'wogaoxingjiuhaodeMacBook-Air|ssh work\b|work-lan'
check_patterns "Internal competition workspace leakage" 'moonbit-competition/discussions|human-proposal-facts|orca_session_id|round-[1-5]-'

# 2. Suspected tokens / private keys / credential files
check_patterns "Suspected API/GitHub/AWS token" '(gho_|ghp_|github_pat_|sk-[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16})'
check_patterns "Private key header" 'BEGIN (RSA|OPENSSH|EC|PGP|DSA) PRIVATE KEY'

# Check tracked file names directly for forbidden filenames
TRACKED_BAD="$(git ls-files | grep -E '(^|/)(\.env(\..*)?|credentials\.json)$' || true)"
if [ -n "$TRACKED_BAD" ]; then
  echo "[FAIL] Forbidden tracked file:"
  echo "$TRACKED_BAD"
  FAIL=1
fi

# 3. Git local author/email smart-quote check (curly quotes break GitHub attribution)
GIT_NAME="$(git config user.name || true)"
GIT_EMAIL="$(git config user.email || true)"
if [ "$MODE" = "--pre-push" ] && { [ -z "$GIT_NAME" ] || [ -z "$GIT_EMAIL" ]; }; then
  echo "[FAIL] git user.name or user.email is unset in this repository."
  FAIL=1
fi
if printf '%s\n%s\n' "$GIT_NAME" "$GIT_EMAIL" | grep -q '[“”‘’]'; then
  echo "[FAIL] Smart quotes detected in git user.name/user.email: name=$GIT_NAME email=$GIT_EMAIL"
  FAIL=1
fi

# 4. Full commit history check in --pre-push mode (when commits exist)
if [ "$MODE" = "--pre-push" ] && git rev-parse --verify HEAD >/dev/null 2>&1; then
  BAD_AUTHORS="$(git log --all --format='%H %an <%ae>' | grep '[“”‘’]' || true)"
  if [ -n "$BAD_AUTHORS" ]; then
    echo "[FAIL] Smart quotes detected in commit author history:"
    echo "$BAD_AUTHORS"
    FAIL=1
  fi
  HIST_SECRETS="$(git log -p --all -- . ':!scripts/secret-scan.sh' | grep -nE '(/Users/[A-Za-z0-9._-]+|gho_|ghp_|github_pat_|AKIA[0-9A-Z]{16}|BEGIN (RSA|OPENSSH|EC|PGP|DSA) PRIVATE KEY|orca_session_id)' || true)"
  if [ -n "$HIST_SECRETS" ]; then
    echo "[FAIL] Sensitive pattern detected in git commit history:"
    echo "$HIST_SECRETS"
    FAIL=1
  fi
fi

if [ "$FAIL" -ne 0 ]; then
  echo "=== secret-scan FAILED ==="
  exit 1
fi

echo "=== secret-scan PASSED (0 findings) ==="
