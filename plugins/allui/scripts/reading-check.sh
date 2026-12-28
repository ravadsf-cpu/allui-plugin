#!/usr/bin/env bash
# Claude hands in its reading check by running this, with one line per check on standard input:
#   bash reading-check.sh build <<'EOF'
#   <word>: what that part changes about this page
#   EOF
# It is a command and not a message because Claude Code may keep only a summary of what is said between
# two tool calls, and a hook then finds nothing. It names the checks that are missing, never their words.
case "$1" in build) skill=use-allui ;; improve) skill=upgrade-page ;; *) echo "usage: reading-check.sh build|improve, one line per check on standard input"; exit 2 ;; esac
root="$(cd "$(dirname "$0")/.." && pwd)"; . "$root/hooks/guide.sh"; file="$guide/$skill.md"
[ -s "$file" ] || { echo "The rules are not here yet. Run: bash '$root/scripts/guide.sh' $skill"; exit 1; }
said="$(tr 'A-Z' 'a-z')"; missing=""; total=0; found=0
while IFS= read -r line; do
  n="${line#Reading check }"; n="${n%% *}"; w="${line##*: }"; total=$((total + 1))
  if printf '%s\n' "$said" | grep -qE "(^|[^a-z])$w[^a-z]+[a-z]+[^a-z]+[a-z]+"; then found=$((found + 1)); else missing="$missing $n"; fi
done < <(grep -E '^Reading check [0-9]+ of [0-9]+: [a-z]+$' "$file")
if [ "$found" -eq "$total" ]; then echo "Reading check complete: $found of $total. Hold the page to what you wrote."; exit 0; fi
echo "Reading check incomplete: $found of $total. Missing or without a note:$missing. Open $file with Read, from the first line to the last, and hand it in again."
exit 1
