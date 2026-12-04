#!/usr/bin/env bash
# Lint and format checks. Usage: scripts/lint.sh [lint|format|prettier|all]
#   lint      SwiftLint against the baseline (fails only on NEW issues)
#   format    swift-format: rewrites the Swift files given, or the files changed vs main
#   prettier  Prettier check for Markdown, JSON and YAML
#   all       lint + prettier (default)
# Setup once: brew install swiftlint   (swift-format ships with Xcode; Prettier runs through npx)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

run_lint() {
  swiftlint lint --quiet --strict --baseline .swiftlint.baseline.json
}

run_format() {
  local files
  if [ "$#" -gt 0 ]; then files=("$@"); else
    files=($(git diff --name-only main -- '*.swift' 2>/dev/null; git ls-files --others --exclude-standard -- '*.swift'))
  fi
  [ "${#files[@]}" -gt 0 ] || { echo "no Swift files to format"; return 0; }
  xcrun swift-format format --in-place "${files[@]}"
}

run_prettier() {
  npx --yes prettier@3 --check "**/*.{md,json,yml,yaml}"
}

case "${1:-all}" in
  lint) run_lint ;;
  format) shift || true; run_format "$@" ;;
  prettier) run_prettier ;;
  all) run_lint; run_prettier ;;
  *) echo "usage: $0 [lint|format|prettier|all]"; exit 2 ;;
esac
