#!/bin/bash
# The small giveaways of generated pages, one page for each. bash tests/tells.test.sh
cd "$(dirname "$0")/.." || exit 1
if ! command -v node >/dev/null || [ -n "$ALLUI_NO_BROWSER" ]; then echo "skipped: no browser for the giveaways"; exit 0; fi
exec node tests/tells.test.mjs
