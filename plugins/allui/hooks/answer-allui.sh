#!/usr/bin/env bash
# PostToolUse (AskUserQuestion): the user has answered "improve or rebuild?" or "want allui to help?". Record it, and hand Claude
# the rules for the path they chose, while the answer is still the newest thing it has read.
input="$(cat)"
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/rules.sh"
sid="$(field session_id)"; cwd="$(field cwd)"
mode="$(get mode)"
# whether to update the plugin is a question of its own, answered in any mode, and never an answer about the page
said_all="${input##*\"answers\"}"; update_answer "$said_all"
case "$mode" in ask|offer) ;; *) exit 0 ;; esac
say() {
  printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"%s"}}\n' "$(printf '%s\n' "$1" | json | sed 's/\\n$//')"
  exit 0
}
# the answers come last, after the question and its options
tail="$(printf '%s' "$said_all" | sed -E "s/$UPDATE_ASKED *,? *//g")"
typed() { printf '%s' "$tail" | grep -oE '": *"([^"\\]|\\.)*"' | head -1 | sed -E 's/^": *"//; s/"$//'; }
case "$input" in
  *"Yes, use allui"*) # may allui help with this one thing?
    a="$(printf '%s' "$tail" | offer_in)"
    said="$(typed)"; [ -n "$a" ] || a="$(consent "$said")"
    if [ -n "$a" ]; then agreed "$a" "$cwd"; say "$(answered "$a")"; fi
    [ -n "$said" ] || exit 0
    put asked 1; say "The user answered in their own words: \"$said\". Do exactly that, and change nothing they did not mention." ;;
  *"Improve this page"*) ;;
  *) exit 0 ;;
esac
start_mode ask "$cwd"; put asked 1
a="$(printf '%s' "$tail" | answer_in)"
if [ -n "$a" ]; then start_mode "$a" "$cwd"; say "$(chosen "$a" "$cwd")"; fi
# something typed instead of picked
said="$(typed)"
a="$(reply "$said")"
if [ -n "$a" ]; then
  start_mode "$a" "$cwd"
  say "The user answered in their own words: \"$said\". Their words come before anything below that differs.
$(chosen "$a" "$cwd")"
fi
[ -n "$said" ] || exit 0
start_mode small "$cwd"
say "The user answered in their own words: \"$said\". Do exactly that and leave the rest of the page as it is. If you cannot tell whether they want the page replaced, ask again: never replace it on a guess."
