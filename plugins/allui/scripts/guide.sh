#!/usr/bin/env bash
# Fetches allui's instructions if they are not here yet, and prints where the part asked for is.
#   bash guide.sh use-allui|upgrade-page|build-page
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/hooks/guide.sh"
rm -f "$guide/.failed"
load_guide
file="$guide/${1:-use-allui}.md"
if [ -s "$file" ]; then echo "Open $file with Read, from the first line to the last (every page of it, if it comes in pages), and follow it."
else echo "$NO_GUIDE"; exit 1; fi
