#!/usr/bin/env bash
# Materialises assets/demo_keys.json from the environment.
#
# The demo Deploy key must never be committed: this repository is public, so a
# key in source is a key published to the world. Instead the key arrives through
# an environment variable (or a local .env.demo file that is git-ignored) and is
# written into an asset at build time.
#
#   DEPLOY_DEMO_KEY=... ./tool/prepare_demo_key.sh
#
# Prefer passing it directly to Flutter, which needs no asset at all:
#
#   flutter build ipa --dart-define=DEPLOY_DEMO_KEY=...
set -euo pipefail

cd "$(dirname "$0")/.."

# Allow a local, git-ignored file for convenience during development.
if [[ -f .env.demo ]]; then
  # shellcheck disable=SC1091
  set -a && source .env.demo && set +a
fi

if [[ -z "${DEPLOY_DEMO_KEY:-}" ]]; then
  echo "DEPLOY_DEMO_KEY is not set; no demo key will be bundled." >&2
  mkdir -p assets
  printf '{}\n' > assets/demo_keys.json
  exit 0
fi

mkdir -p assets
python3 - "$DEPLOY_DEMO_KEY" <<'PY'
import json, sys

key = sys.argv[1]
with open('assets/demo_keys.json', 'w', encoding='utf-8') as handle:
    json.dump({'deploy': key}, handle, ensure_ascii=False, indent=2)
    handle.write('\n')
print('Wrote assets/demo_keys.json for provider: deploy')
PY
