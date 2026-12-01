#!/usr/bin/env bash
# Materialises assets/demo_keys.json from the environment.
#
# The keys that ship with a build must never be committed: this repository is
# public, so a key in source is a key published to the world. They arrive through
# environment variables (or a local .env.demo file that is git-ignored) and are
# written into an asset at build time.
#
#   DEPLOY_DEMO_KEY=... TAVILY_DEMO_KEY=... ./tool/prepare_demo_key.sh
#
# Prefer passing them directly to Flutter, which needs no asset at all:
#
#   flutter build ipa \
#     --dart-define=DEPLOY_DEMO_KEY=... \
#     --dart-define=TAVILY_DEMO_KEY=...
set -euo pipefail

cd "$(dirname "$0")/.."

# Allow a local, git-ignored file for convenience during development.
if [[ -f .env.demo ]]; then
  # shellcheck disable=SC1091
  set -a && source .env.demo && set +a
fi

# Accept both the generic name and the one used in .env.demo.
if [[ -z "${TAVILY_DEMO_KEY:-}" && -n "${TAVILY_API_KEY:-}" ]]; then
  export TAVILY_DEMO_KEY="$TAVILY_API_KEY"
fi

python3 - <<'PY'
import json, os

keys = {}
deploy = os.environ.get('DEPLOY_DEMO_KEY', '').strip()
tavily = os.environ.get('TAVILY_DEMO_KEY', '').strip()
if deploy:
    keys['deploy'] = deploy
if tavily:
    keys['tavily'] = tavily

os.makedirs('assets', exist_ok=True)
with open('assets/demo_keys.json', 'w', encoding='utf-8') as handle:
    json.dump(keys, handle, ensure_ascii=False, indent=2)
    handle.write('\n')

if keys:
    print('Wrote assets/demo_keys.json for: ' + ', '.join(sorted(keys)))
else:
    print('No demo keys set; wrote an empty asset.')
PY
