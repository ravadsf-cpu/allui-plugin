#!/bin/bash
# The question about a newer version, and the components somebody saved. bash tests/news.test.sh
. "$(dirname "$0")/setup.sh"
. "$(dirname "$0")/session.sh"
. "$H/lib.sh"
# ---- a newer version: said once a day, only while allui is at work, and never again after a no
have="$(installed)"
out() { rm -f "$guide/.version" "$guide/.version-failed"; printf '{"version":"%s"}' "$1" > "$T/version.json"; }
fresh() { rm -rf "$ALLUI_KEEP_DIR"; }
while IFS='|' read -r want a b; do ok "later: $a $b" "$want" "$(later "$a" "$b" && echo yes || echo no)"; done <<'L'
yes|2.10.0|2.9.9
no|2.9.9|2.10.0
no|2.20.0|2.20.0
yes|3.0.0|2.99.99
yes|2.20.1|2.20.0
L
upd() { printf '{%s,"hook_event_name":"PostToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"allui 9.9.9 is out and you have %s. Update it?"}]},"tool_response":{"answers":{%s}}}' "$(base)" "$have" "$1" | "$H/answer-allui.sh"; }
Q="\"allui 9.9.9 is out and you have $have. Update it?\""
out 0.0.1; fresh; begin empty; hasnt "nothing newer" "$(say 'make me a landing page')" "NEWER ALLUI"
out 9.9.9; fresh; begin empty; o="$(say 'make me a landing page')"; has "newer" "$o" "9.9.9 is out and you have $have"; has "newer: how" "$o" "claude plugin marketplace add"; has "newer: still the rules" "$o" "allui rules for this UI task"
[ "${#o}" -lt 10000 ] && ok "fits" 1 1 || ok "fits in one message" "<10000" "${#o}"
begin empty; hasnt "not twice a day" "$(say 'make me a landing page')" "NEWER ALLUI"
touch -t 202001010000 "$ALLUI_KEEP_DIR/update-told"; begin a; has "again the next day, beside the other question" "$(say 'upgrade my website')" "9.9.9 is out"
fresh; begin a; hasnt "not when allui has no part in it" "$(say 'fix the login bug')" "9.9.9"; has "and it is still said later" "$(say 'redesign my site')" "9.9.9 is out"
# both questions answered together, either way round, and each answer goes to its own question
A='"Should I improve the page you have, or rebuild it from scratch?":"Improve this page"'
both() { printf '{%s,"hook_event_name":"PostToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"options":[{"label":"Improve this page"},{"label":"Rebuild from scratch"}]}]},"tool_response":{"answers":{%s}}}' "$(base)" "$1" | "$H/answer-allui.sh"; }
for order in "$Q:\"Not now\",$A" "$A,$Q:\"Not now\""; do
  fresh; begin a; say 'upgrade my website' >/dev/null; o="$(both "$order")"; valid "both" "$o"; ok "both: improve" improve "$(mode)"; has "both" "$o" "IMPROVE"; ok "both: no is kept" 9.9.9 "$(cat "$ALLUI_KEEP_DIR/update-declined")"
done
fresh; begin a; say 'upgrade my website' >/dev/null; o="$(both "$Q:\"Not now\",\"Should I improve the page you have, or rebuild it from scratch?\":\"only the footer\"")"; has "typed about the page" "$o" 'own words: \"only the footer\"'
fresh; begin empty; say 'make me a landing page' >/dev/null; ok "asked by itself" "" "$(upd "$Q:\"Not now\"")"; ok "no is kept" 9.9.9 "$(cat "$ALLUI_KEEP_DIR/update-declined")"; ok "still building" new "$(mode)"
touch -t 202001010000 "$ALLUI_KEEP_DIR/update-told"; begin empty; hasnt "no means no" "$(say 'make me a landing page')" "9.9.9"
out 9.9.10; begin empty; has "the one after it is news again" "$(say 'make me a landing page')" "9.9.10 is out"
out 9.9.9; fresh; begin empty; say 'make me a landing page' >/dev/null; upd "$Q:\"Update it for me\"" >/dev/null; ok "yes is not a no" "" "$(cat "$ALLUI_KEEP_DIR/update-declined" 2>/dev/null)"
# the server down: nothing is said, and the page is not held up
fresh; rm -f "$guide/.version" "$guide/.version-failed" "$T/version.json"; begin empty; o="$(say 'make me a landing page')"; hasnt "server down" "$o" "NEWER ALLUI"; has "server down" "$o" "allui rules"
# said by the user
out 9.9.9; begin a; has "update allui" "$(say 'update allui')" "scripts/update.sh"; ok "no page is touched" "" "$(mode)"; begin a; has "please" "$(say 'can you update the allui plugin?')" "" ; has "don't" "$(say 'don’t update allui')" "update.sh' no"; hasnt "about a page" "$(say 'update the hero with allui')" "plugin itself updated"
# the script itself, with a stand-in for the claude command
mkdir -p "$T/bin"; cat > "$T/bin/claude" <<'C'
#!/usr/bin/env bash
echo "$*" >> "$T/calls"
case "$*" in "plugin update"*) [ -e "$T/refuse" ] && { echo "no network"; exit 1; }; echo 9.9.9 > "$T/now" ;; "plugin list") printf '  ❯ allui-lite@allui-plugins\n    Version: 1.0.0\n\n  ❯ allui@allui-plugins\n    Version: %s\n' "$(cat "$T/now")" ;; esac
C
chmod +x "$T/bin/claude"; export T; echo "$have" > "$T/now"
up() { PATH="$T/bin:$PATH" bash "$here/plugins/allui/scripts/update.sh" $1; }
touch "$T/refuse"; o="$(up)"; has "it did not go through" "$o" "claude plugin install allui@allui-plugins"; has "and why" "$o" "no network"; rm "$T/refuse"
has "it did" "$(up)" "allui is now 9.9.9"; has "told no" "$(up no)" "not mentioned again"; out "$have"; has "nothing to do" "$(up)" "is the newest version"

# ---- the components they saved: given once, used in every project, gone when they say so
out 0.0.1; fresh; L=https://www.allui.app/saved/abcdefghij234567abcd; export ALLUI_SAVED_URL="file://${T// /%20}/list.txt"
printf '2 components saved on allui, newest first.\n- Aurora [aurora] (x; y): z\n- Beam [beam] (x; y): z\n' > "$T/list.txt"
P="These are the components I saved on allui: $L\\nUse the ones that fit when you design pages for me."
begin empty; o="$(say "$P")"; has "given" "$o" "Kept: the user's 2"; ok "nothing is built for it" "" "$(mode)"; ok "kept" "$L" "$(cat "$ALLUI_KEEP_DIR/saved")"
begin empty; o="$(say 'make me a landing page')"; has "used" "$o" "2 COMPONENTS ON ALLUI"; [ "${#o}" -lt 10000 ] && ok fits 1 1 || ok "fits in one message" "<10000" "${#o}"
begin m; has "one thing in a finished site" "$(say 'use allui for the navbar')" "2 COMPONENTS"; hasnt "not for a bug" "$(say 'fix the login bug')" "COMPONENTS"
begin a; hasnt "not before they choose" "$(say 'upgrade my website')" "2 COMPONENTS"; has "after they choose" "$(answer 'Improve this page')" "2 COMPONENTS"
fresh; begin empty; o="$(say "make me a landing page for a bakery. $P")"; has "given with a request" "$o" "allui rules"; has "given with a request" "$o" "2 COMPONENTS"; ok "a page" new "$(mode)"
begin a; o="$(say "fix the login bug. $P")"; ok "given with something else: kept, and quiet" "" "$o"
begin empty; say 'make me a landing page' >/dev/null; say "$P" >/dev/null; ok "given in the middle of a build" new "$(mode)"
echo '1 component saved on allui, newest first.' > "$T/list.txt"; begin empty; has "one" "$(say 'make me a landing page')" "ONE COMPONENT"
rm "$T/list.txt"; begin empty; has "server down: the last copy" "$(say 'make me a landing page')" "ONE COMPONENT"
echo '0 components saved on allui.' > "$T/list.txt"; begin empty; hasnt "none saved" "$(say 'make me a landing page')" "ON ALLUI FOR YOU"
ok "somebody else's address" "" "$(saved_link 'https://evil.example/saved/abcdefghij234567abcd')"
begin a; has "forget" "$(say 'forget my allui bookmarks')" "no longer used"; ok "forgotten" "" "$(cat "$ALLUI_KEEP_DIR/saved" 2>/dev/null)"; begin a; hasnt "not every forget" "$(say 'remove the list from my page')" "no longer used"
unset ALLUI_SAVED_URL

finish
