#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

echo "1. Checking §8 forbidden UI constructs..."
if grep -rnE "\bCanvas\b|UIViewRepresentable|UIViewControllerRepresentable|ButtonStyle|ToggleStyle|ListStyle" Sources/SilverTape; then
  echo "ERROR: Forbidden UI construct found in Sources/SilverTape"
  exit 1
fi

echo "2. Checking §6.1 no-networking-imports in SummarizationKit..."
if grep -rnE "URLSession|Network|CFNetwork" Sources/SummarizationKit; then
  echo "ERROR: Forbidden networking reference in Sources/SummarizationKit"
  exit 1
fi

echo "3. Checking PolyForm Noncommercial license headers..."
missing=0
while IFS= read -r -d '' f; do
  if ! head -n 5 "$f" | grep -q "PolyForm Noncommercial License 1.0.0"; then
    echo "Missing license header: $f"
    missing=1
  fi
done < <(find Sources Tests -type f -name '*.swift' -print0)
[[ "$missing" -eq 0 ]]

echo "4. Checking parity with Android shared/..."
"$SCRIPT_DIR/check-parity.sh"

echo "All iOS audits passed!"
