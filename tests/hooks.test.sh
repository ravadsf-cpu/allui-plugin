#!/bin/bash
# Runs the hooks the way Claude Code does, over made-up sessions. bash tests/hooks.test.sh
. "$(dirname "$0")/setup.sh"
. "$(dirname "$0")/session.sh"

# what each way of asking means, when there is a page to lose
. "$H/lib.sh"
while IFS='|' read -r want text; do ok "classify: $text" "$want" "$(classify "$text")"; done <<'L'
ask|upgrade my website
ask|Upgrade this site using allui
ask|make this page better
ask|improve the landing page
ask|redesign my portfolio
ask|make it look cooler
ask|make me a landing page
ask|build a landing page with a hero and pricing
ask|/allui:upgrade-page
ask|/allui:build-page landing page for a bakery
ask|my site looks boring
ask|rebuild the site and upgrade it
rebuild|rebuild it from scratch
rebuild|start over
rebuild|scrap this and design a brand new page
rebuild|redo the whole page
rebuild|/allui:build-page rebuild it from scratch
rebuild|make it better, start over from scratch
improve|upgrade my site but don't rebuild it
improve|don’t start over, make the site nicer
improve|keep the design and make it cooler
improve|just polish the page
improve|improve the page without replacing it
small|make the hero bigger
small|rebuild the navbar
small|fix the typo on the page
small|make the button on my landing page blue
small|add a cool background to the page
addpage|add a pricing page
addpage|create another page for the team
L
while IFS='|' read -r want text; do ok "reply: $text" "$want" "$(reply "$text")"; done <<'L'
improve|improve it
improve|just upgrade what I have
improve|1
improve|the first one
rebuild|2
rebuild|rebuild
rebuild|from scratch please
|what is the difference?
L

# upgrade, then the question, then improve
begin a; o="$(say 'upgrade my website with allui')"; has upgrade "$o" "ASK FIRST"; hasnt upgrade "$o" "Standing orders"; ok upgrade ask "$(mode)"
o="$(stop)"; ok "may stop to wait for the answer" "" "$o"
o="$(kit)"; valid gate "$o"; has "page_kit before asking" "$o" '"permissionDecision":"deny"'
o="$(answer 'Improve this page')"; valid answer "$o"; has answer "$o" "chose to IMPROVE"; hasnt answer "$o" "Draw ledger"; ok answer improve "$(mode)"
o="$(edit)"; valid gate "$o"; has "edit before reading" "$o" "0 of the 4 reading checks"
wrote "Reading check: $(words upgrade-page)"; ok "edit after reading" "" "$(edit)"
used Edit '"file_path":"x.tsx"'
o="$(stop)"; valid stop "$o"; has "nothing added" "$o" "No allui component was added"; hasnt "improve is not a rebuild" "$o" "real sites"; hasnt "improve is not a rebuild" "$o" "at least 6"
used __get_component '"slug":"x"'; used Bash '"command":"npm run build; screenshot a.png"'; result "Compiled successfully\\nALLUI RENDER CHECK: PASS\\n  measured: x"
o="$(stop)"; valid review "$o"; has review "$o" "recognisably the same page"; ok "then done" "" "$(stop)"
o="$(say 'make the page even cooler')"; has "stays an improvement" "$o" "chose to IMPROVE"

# improve, but the page was replaced
begin b; say 'improve my site' >/dev/null; answer 'Improve this page' >/dev/null
echo 'export default function P(){return <main><h1>Something else entirely</h1></main>}' > "$proj/app/page.tsx"; used Edit '"file_path":"x"'
has "replaced page" "$(stop)" "has been rewritten"

# improving protects what the page says and shows, and lets a stiff section be laid out again
rich() { # name: a page with real copy, pictures, colours, a typeface and a second route
  site "$T/$1"; mkdir -p "$T/$1/app/about"; echo 'export default function About(){return <main>About the bakery and the people in it</main>}' > "$T/$1/app/about/page.tsx"
  echo 'import { Bitter } from "next/font/google";' > "$T/$1/app/layout.tsx"
  printf ':root{--ink:#102030;--paper:#f0e0d0;--rust:#b04020;--sea:#204060;--line:#c0c0c0}\n' > "$T/$1/app/globals.css"
  { echo 'const DAYS = [{ title: "Saturday morning in the bakehouse", text: "You weigh the flour and learn how the dough should feel" }];'; echo 'export default function Page() { return (<main>'
    for i in one two three four five six seven eight; do echo "<section className=\"grid grid-cols-[44%_56%] py-20\"><img className=\"h-full w-full object-cover\" src=\"/photos/$i.webp\" /><div className=\"flex flex-col gap-4 p-10\"><h2 className=\"text-4xl\">Loaf number $i comes out of the oven</h2><p>We bake the $i loaf on the old stone floor, and you take it home warm in a paper bag.</p></div></section>"; done; echo '</main>)}'; } > "$T/$1/app/page.tsx"; }
improving() { rich "$1"; begin "$1"; say 'upgrade my site' >/dev/null; answer 'Improve this page' >/dev/null; used Edit '"file_path":"x"'; }
improving la; perl -pi -e 's/grid grid-cols-\[44%_56%\] py-20/relative min-h-[120svh] grid lg:grid-cols-[var(--line)_1fr]/; s/h-full w-full object-cover/absolute -bottom-24 left-0 w-3\/5/; s/flex flex-col gap-4 p-10/col-start-2 self-end p-16/; s/(the old stone) floor/<Mark>$1<\/Mark> floor/' "$proj/app/page.tsx"; hasnt "laid out again" "$(stop)" "has been rewritten"
improving lb; perl -pi -e 's/Loaf number (\w+) comes out of the oven/Fresh $1/; s/We bake the .*? paper bag\./Taste something new today with us, friend./; s/You weigh the flour.*?feel/A day of baking fun for all/' "$proj/app/page.tsx"; o="$(stop)"; valid words "$o"; has "words replaced" "$o" "of its words are left"
improving lc; perl -pi -e 's/photos\/(\w+)\.webp/art\/new-$1-v2.webp/' "$proj/app/page.tsx"; has "pictures replaced" "$(stop)" "pictures and films are left"
improving ld; echo 'import { Sora } from "next/font/google";' > "$proj/app/layout.tsx"; has "typeface replaced" "$(stop)" "typeface Bitter is gone"
improving le; printf ':root{--ink:#000011;--paper:#ffffee;--rust:#ff00aa;--sea:#00ffaa;--line:#c0c0c0}\n' > "$proj/app/globals.css"; has "colours replaced" "$(stop)" "of its colours are left"
improving lf; rm -r "$proj/app/about"; has "route removed" "$(stop)" "app/about/page.tsx is gone"
improving lg; perl -0pi -e 's/<section className="[^"]*"><img className="[^"]*" (src="[^"]*") \/><div className="[^"]*"><h2 className="[^"]*">(.*?)<\/h2><p>(.*?)<\/p><\/div><\/section>/<Panel $1>\n<Big>$2<\/Big>\n<Small>$3<\/Small>\n<\/Panel>/g' "$proj/app/page.tsx"; sed -i.bak 's/^const DAYS.*//' "$proj/app/page.tsx"; rm "$proj/app/page.tsx.bak"; hasnt "short page, same words" "$(stop)" "of its pictures"
# a request for one part never set a baseline, so nothing is claimed about it
begin a; ok "no baseline" "" "$(rm -f "$dir/$sid.before"; lost "$proj")"

# the slight fade between two sections: let through when marked, straight up or down, twice in a file at most
F="$T/fade.css"; tells() { printf '%s\n' "$1" > "$F"; put mode new; printf '{%s,"tool_input":{"file_path":"%s"}}' "$(base)" "$F" | "$H/scan-tells.sh"; }
ok "marked fade" "" "$(tells '/* allui:allow-fade hero into the week */
.join{background:linear-gradient(to bottom, var(--sea), var(--paper))}')"
ok "marked on its line" "" "$(tells '.join{background:linear-gradient(180deg, #123, #fff)} /* allui:allow-fade */')"
has "unmarked" "$(tells '.hero{background:linear-gradient(to bottom, #123, #fff)}')" "GRADIENT BACKGROUND"
has "marked but diagonal" "$(tells '.hero{background:linear-gradient(135deg, #123, #fff)} /* allui:allow-fade */')" "GRADIENT BACKGROUND"
has "marked but radial" "$(tells '.hero{background:radial-gradient(#123, #fff)} /* allui:allow-fade */')" "GRADIENT BACKGROUND"
o="$(tells '.a{background:linear-gradient(#123, #fff)} /* allui:allow-fade */
.b{background:linear-gradient(#123, #fff)} /* allui:allow-fade */
.c{background:linear-gradient(#123, #fff)} /* allui:allow-fade */')"; has "a third fade" "$o" "3:.c"; hasnt "the first two" "$o" "1:.a"; valid "scan" "$o"
has "the mark excuses nothing else" "$(tells '.a{background:linear-gradient(#123, #fff);text-shadow:0 0 9px #fff} /* allui:allow-fade */')" "BEHIND LETTERS"

# rebuild
begin c; say 'upgrade my site' >/dev/null; o="$(answer 'Rebuild from scratch')"; valid rebuild "$o"; has rebuild "$o" "Standing orders"; ok rebuild rebuild "$(mode)"
has "rebuild gate" "$(edit)" "of the $(words use-allui | wc -w | tr -d " ") reading checks"; has "sent together is one attempt" "$(edit)" "deny"; has "still one" "$(edit)" "deny"; put deniedat 1; has "gate twice" "$(edit)" "deny"; put deniedat 1; ok "never locks" "" "$(edit)"
used Edit '"file_path":"x.tsx"'; o="$(stop)"; valid stop "$o"; has "from-scratch checks" "$o" "It never looked at how real sites differ"; has "reading at the end" "$o" "read the rules to the end"
stop >/dev/null; o="$(stop)"; valid review "$o"; has review "$o" "First open"; has review "$o" "use-allui.md again"
o="$(stop)"; valid last "$o"; has "review without reading" "$o" "did not happen"; ok "then done" "" "$(stop)"

# said plainly: no question
begin d; o="$(say 'rebuild my site from scratch')"; hasnt plain "$o" "ASK FIRST"; has plain "$o" "Standing orders"; ok plain rebuild "$(mode)"
begin e; o="$(say 'make my site cooler but do not rebuild it')"; has plain "$o" "chose to IMPROVE"

# asked and answered in words, no question tool
begin f; say 'make this page better' >/dev/null; wrote "Should I improve it or rebuild it from scratch?"; ok "waits" "" "$(stop)"
o="$(say 'improve it')"; has "in words" "$o" "chose to IMPROVE"
begin g; say 'make this page better' >/dev/null; wrote "Improve it, or rebuild it?"; o="$(say 'rebuild')"; has "in words" "$o" "Standing orders"
begin h; say 'make this page better' >/dev/null; wrote "Improve it, or rebuild it?"; say 'the latter' >/dev/null; ok "still open" ask "$(mode)"; ok "goes through" "" "$(kit)"; used Skill '"skill":"allui:build-page"'; edit >/dev/null; ok "path taken" rebuild "$(mode)"

# the answer hook never ran: the transcript has it
begin i; say 'upgrade my site' >/dev/null; used AskUserQuestion '"q":1'
result 'Your questions have been answered: \"Should I improve the page you have, or rebuild it from scratch?\"=\"Improve this page\". You can now continue.'; edit >/dev/null; ok "from the transcript" improve "$(mode)"
# something typed instead
begin j; say 'upgrade my site' >/dev/null; o="$(answer 'only touch the footer')"; valid typed "$o"; has typed "$o" "Do exactly that"; ok typed small "$(mode)"
# a different question does not settle it
begin k; say 'upgrade my site' >/dev/null; printf '{%s,"tool_name":"AskUserQuestion","tool_response":{"answers":{"Which photos?":"None"}}}' "$(base)" | "$H/answer-allui.sh"; ok "other question" ask "$(mode)"
# starting to rebuild is not an answer
begin l; say 'upgrade my site' >/dev/null; used Skill '"skill":"allui:build-page"'; has "no question asked" "$(edit)" "ASK FIRST"

# no page yet, and a starter page: build, no question
begin empty; o="$(say 'make me a landing page')"; hasnt "no page" "$o" "ASK FIRST"; has "no page" "$o" "Standing orders"; ok "no page" new "$(mode)"
begin starter; o="$(say 'make me a landing page')"; hasnt starter "$o" "ASK FIRST"; ok starter new "$(mode)"
# a part, a further page, and things that are not about the page
begin m; ok "spelled out" "" "$(say 'make the hero bigger')"; ok "spelled out" quiet "$(mode)"; ok "spelled out" "" "$(edit)"
ok "not UI" "" "$(say 'why is the database slow')"; ok "not UI" quiet "$(mode)"; ok "dependencies" "" "$(say 'upgrade next to 16')"

# what a request means in a finished project
while IFS='|' read -r want text; do ok "meant: $text" "$want" "$(meant "$text" 0)"; done <<'L'
quiet|fix the login bug, users get logged out after refresh
quiet|why is the dashboard slow to load?
quiet|the page crashes when I click save, fix it
quiet|add a delete button to the invoices table
quiet|refactor the UserCard component to use server actions
quiet|build a CSV export for the app
quiet|create an API route for the store
quiet|I need the app to send an email when an invoice is overdue
quiet|write tests for the settings page
quiet|make the checkout page load faster
quiet|add stripe to my website
quiet|deploy the site to vercel
quiet|can you explain what this component does?
quiet|need to update the product price in the database
quiet|make the search better
quiet|upgrade it to next 16
quiet|improve the app's performance
quiet|start over, the tests are still failing
quiet|rebuild the docker image from scratch
quiet|rewrite the backend in rust from scratch
quiet|don't replace the config, add a field
quiet|make this button blue
quiet|fix the typo in the footer
quiet|looks good, push it
quiet|cool, now commit that
quiet|it looks like the page crashes on load
quiet|redesign the database schema
quiet|design a caching layer for the api
quiet|the hero animation is broken on safari
quiet|add a premium plan to billing
quiet|the pricing section shows the wrong price, fix it
quiet|run prettier on the footer
quiet|add polish translations to the site
quiet|clean up the styles in the header component
maybe|rebuild the app and run it
maybe|upgrade it
offer|add a settings page where users change their password
offer|add a testimonials section
offer|make the hero cooler
ask|make my dashboard look better
ask|redesign the landing page
ask|upgrade my website
ask|build me a new landing page
ask|this page looks boring
ask|make it look like Linear
ask|my site looks old and is slow
ask|can you make this look more professional
offer|add an animated background
ask|/allui:upgrade-page
rebuild|rebuild my homepage from scratch
improve|keep the design and make the page nicer
L
ok "allui already here: upgrade it" ask "$(meant 'upgrade it' 1)"; ok "allui already here: from scratch" rebuild "$(meant 'rebuild it from scratch' 1)"

# something new in a finished project: Claude asks whether allui may help, and each answer counts
may() { printf '{%s,"hook_event_name":"PostToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Want allui to help design this?","options":[{"label":"Yes, use allui"},{"label":"No, keep it plain"},{"label":"Never in this project"}]}]},"tool_response":{"answers":{"Want allui to help design this?":"%s"}}}' "$(base)" "$1" | "$H/answer-allui.sh"; }
skill() { printf '{%s,"hook_event_name":"PreToolUse","tool_name":"Skill","tool_input":{"skill":"%s"}}' "$(base)" "$1" | "$H/gate-allui.sh"; }
begin m; o="$(say 'add a pricing page')"; has offer "$o" "Want allui to help"; hasnt offer "$o" "Standing orders"; ok offer offer "$(mode)"
ok "may stop to wait" "" "$(stop)"; ok "building it plainly is allowed" "" "$(edit)"; o="$(fetch)"; valid "fetch first" "$o"; has "fetch before a yes" "$o" "Want allui to help"
o="$(may 'Yes, use allui')"; valid yes "$o"; has yes "$o" "always part of the site"; ok yes help "$(mode)"; ok "yes: fetch" "" "$(fetch)"; ok "yes: edit" "" "$(edit)"; has "yes: not a whole site" "$(kit)" "whole new site"
used Edit '"file_path":"x"'; used __get_component '"slug":"x"'; o="$(stop)"; valid look "$o"; has "nobody looked" "$o" "never looked"; ok "asked once" "" "$(stop)"
begin m; say 'add a pricing page' >/dev/null; o="$(may 'No, keep it plain')"; has no "$o" "the normal way"; ok no quiet "$(mode)"; has "no means no" "$(fetch)" "rather not"; has "no means no" "$(skill allui:build-page)" "rather not"
ok "the next request is new" "" "$(say 'fix the login bug')"; has "and asks again" "$(say 'add a careers page')" "Want allui to help"
begin m; say 'add a pricing page' >/dev/null; wrote "Want allui to help design it?"; has "yes, in words" "$(say 'yes please')" "always part of the site"
begin m; say 'add a pricing page' >/dev/null; wrote "Want allui to help design it?"; say 'no thanks' >/dev/null; ok "no, in words" quiet "$(mode)"
begin m; say 'add a pricing page' >/dev/null; wrote "Want allui to help design it?"; say 'the first one' >/dev/null; ok "unclear stays open" offer "$(mode)"; ok "and goes through" "" "$(fetch)"
begin m; say 'add a pricing page' >/dev/null; o="$(may 'only the price table')"; valid typed "$o"; has "typed" "$o" "only the price table"; ok "typed goes through" "" "$(fetch)"
begin m; say 'add a pricing page' >/dev/null; used AskUserQuestion '"q":1'; result 'Your questions have been answered: \"Want allui to help design this?\"=\"No, keep it plain\".'; fetch >/dev/null; ok "from the transcript" quiet "$(mode)"
has "by name" "$(begin m; say 'use allui for the navbar')" "always part of the site"

# Claude reaching for allui by itself, before anybody said yes
begin m; say 'fix the login bug' >/dev/null; o="$(skill allui:build-page)"; valid reach "$o"; has "skill on its own" "$o" "ASK FIRST"; ok "skill on its own" ask "$(mode)"; ok "another skill" "" "$(skill pdf)"
begin m; has "page_kit on its own" "$(kit)" "ASK FIRST"; begin m; has "a piece on its own" "$(fetch)" "Want allui to help"
begin empty; ok "nothing to lose" "" "$(skill allui:build-page)"; ok "nothing to lose" new "$(mode)"; begin empty; ok "not a page" "" "$(say 'write an API route for the store')"

# a rebuild that was dropped before it began does not follow the user into the next job; one under way does
begin m; say 'rebuild my site from scratch' >/dev/null; say 'actually fix the login bug first' >/dev/null; ok "dropped" quiet "$(mode)"; ok "dropped" "" "$(edit)"
begin m; say 'rebuild my site from scratch' >/dev/null; say 'people order by email, no photos' >/dev/null; ok "still going" rebuild "$(mode)"

# off and on, across sessions
site "$T/off"; begin off; has off "$(say 'allui off')" "now off"; ok off "" "$(say 'redesign my site')"; begin off; ok "another session" "" "$(say 'make my site look better')"; has "off for tools too" "$(kit)" "turned allui off"
has "asked for by name" "$(say '/allui:upgrade-page')" "ASK FIRST"; has on "$(say 'allui on')" "on again"; has on "$(say 'redesign my site')" "ASK FIRST"
site "$T/never"; begin never; say 'add a pricing page' >/dev/null; has never "$(may 'Never in this project')" "now off"; begin never; ok never "" "$(say 'add a careers page')"

# screens kept somewhere unusual are still screens
mkdir -p "$T/views/src/views"; echo '{}' > "$T/views/package.json"; { echo 'export const Invoices = () => <div>'; printf 'x%.0s' $(seq 300); echo '</div>'; } > "$T/views/src/views/Invoices.tsx"
begin views; has views "$(say 'make my app look better')" "ASK FIRST"

# a site people use: never a rebuild unless they say so
site "$T/live"; mkdir -p "$T/live/.vercel"; echo '{}' > "$T/live/.vercel/project.json"; echo '{"dependencies":{"stripe":"1","next-auth":"5"}}' > "$T/live/package.json"
begin live; o="$(say 'upgrade my website')"; has live "$o" "KEEP THE PAGE"; has live "$o" "takes payments"; hasnt live "$o" 'option "Rebuild'
one() { printf '{%s,"tool_name":"AskUserQuestion","tool_input":{"questions":[{"options":[{"label":"Improve this page"},{"label":"Only one part of it"}]}]},"tool_response":{"answers":{"How much should I touch?":"%s"}}}' "$(base)" "$1" | "$H/answer-allui.sh"; }
o="$(one 'Improve this page')"; valid live "$o"; ok live improve "$(mode)"
begin live; say 'upgrade my website' >/dev/null; o="$(one 'Only one part of it')"; has "one part" "$o" "Do exactly that"; ok "one part" small "$(mode)"
begin live; say 'upgrade my website' >/dev/null; one 'rebuild from scratch' >/dev/null; ok "told in words" rebuild "$(mode)"
begin live; say 'rebuild my site from scratch' >/dev/null; ok "told plainly" rebuild "$(mode)"
begin live; say 'upgrade my website' >/dev/null; put asked 1; say 'nobody uses it yet' >/dev/null; hasnt "told it has no users" "$(say 'upgrade my website')" "KEEP THE PAGE"
ok "one sign is not enough" "" "$(echo '{"dependencies":{"stripe":"1"}}' > "$T/k/package.json"; people "$T/k")"; ok ".env is never read" 0 "$(grep -c 'cat.*\.env\|< .*\.env' "$H/scope.sh")"

# before a rebuild the old page goes on a branch, unsaved changes and all, and nothing in the folder moves
site "$T/git"; g() { git -C "$T/git" -c user.name=t -c user.email=t@t "$@"; }; g init -q; g add -A; g commit -qm one; echo '// unsaved' >> "$T/git/app/page.tsx"; was="$(cat "$T/git/app/page.tsx")"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t; begin git; o="$(say 'rebuild my site from scratch')"; b="$(g branch --list 'before-allui-*' | tr -d ' *')"; has kept "$o" "$b"; ok "kept something" 1 "$(printf '%s\n' "$b" | grep -c before-allui)"
ok "unsaved work kept" 1 "$(g show "$b:app/page.tsx" | grep -c unsaved)"; ok "folder untouched" "$was" "$(cat "$T/git/app/page.tsx")"; ok "still unsaved" " M app/page.tsx" "$(g status --short)"
begin c; has "no history" "$(say 'rebuild my site from scratch')" "no git history"

# every file is checked, and only acted on when allui was asked to act, about Claude's own lines
file() { printf '{%s,"hook_event_name":"PostToolUse","tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$(base)" "$1" | "$H/scan-tells.sh"; }
site "$T/scan"; P="$T/scan/app/page.tsx"; echo '<h1 className="bg-clip-text">An old heading of theirs</h1>' >> "$P"
begin scan; say 'fix the login bug' >/dev/null; ok "a bug fix is left alone" "" "$(file "$P")"; has "but it was checked" "$(cat "$G/$sid.noticed")" "gradient-filled text"
has "and comes up when there is a question" "$(say 'make my site look better')" "gradient-filled text"
answer 'Improve this page' >/dev/null; ok "their lines are theirs" "" "$(file "$P")"; echo '<p className="animate-pulse">A new line from Claude</p>' >> "$P"; o="$(file "$P")"; valid scan "$o"; has "its own lines are not" "$o" "PULSING"; hasnt "its own lines are not" "$o" "GRADIENT-FILLED"
begin scan; say 'fix the login bug' >/dev/null; file "$P" >/dev/null; site "$T/scan"; file "$P" >/dev/null; ok "fixed since" "" "$(cat "$G/$sid.noticed")"

# the reading check is handed in by command, because what is said between tool calls may not be kept
R="$here/plugins/allui/scripts/reading-check.sh"; notes=""; for x in $(words use-allui); do notes="$notes$x: changes the first screen
"; done
o="$(printf '%s' "$notes" | bash "$R" build)"; all="$(words use-allui | wc -w | tr -d " ")"; has "handed in" "$o" "complete: $all of $all"
o="$(printf '%s' "$notes" | grep -v anvil | bash "$R" build)"; has "one missing" "$o" "note: $(words use-allui | tr " " "\n" | grep -n anvil | cut -d: -f1)."; hasnt "one missing" "$o" anvil
o="$(words use-allui | bash "$R" build)"; hasnt "words with no notes" "$o" "complete: $all"
o="$(for x in $(words upgrade-page); do echo "$x: keep the hero as is"; done | bash "$R" improve)"; has "improve" "$o" "4 of 4"
begin a; say 'rebuild my site from scratch' >/dev/null; handed="$(words use-allui | tr -s " " "\n" | sed "s/$/: changes the hero\\\\n/" | tr -d "\n")"; log "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"name\":\"Bash\",\"input\":{\"command\":\"bash x/reading-check.sh build <<EOF\\n${handed}EOF\"}}]}}"; has "stored as Claude Code stores it" "$(tail -1 "$tr")" "\nlantern:"; ok "counts as read" "" "$(edit)"

# what the scan of a written file says, line by line, and the near misses it lets through
src() { begin scan; rm -f "$dir/$sid.areas"; put mode new; f="$T/scan/$1"; mkdir -p "$(dirname "$f")"; printf '%s\n' "$2" > "$f"; file "$f"; }
while IFS='|' read -r want text; do o="$(src part.tsx "$text")"; valid "$want" "$o"; has "scan: $text" "$o" "$want"; done <<'L'
PLACEHOLDER LEAKAGE|<p>Jane Doe, head of bread</p>
PLACEHOLDER LEAKAGE|<img src="https://picsum.photos/300" alt="" />
PHOTOGRAPH LOADED FROM A STOCK SITE|<img src="https://images.unsplash.com/photo-1" alt="A loaf" />
MORE WORDS THAT FIT ANY PRODUCT|<p>Transform your mornings</p>
ERROR OR EMPTY WORDS|<p>Something went wrong</p>
ERROR OR EMPTY WORDS|<h1>Oops, that page is gone</h1>
TRANSITION ON EVERYTHING|<a className="transition-all duration-300" href="/rye">Rye</a>
ZOOM BLOCKED|export const viewport = { width: "device-width", maximumScale: 1 };
FULL HEIGHT IN vh|<main className="h-screen">
GROUND FIXED|<div className="bg-fixed">
WHOLE ICON SET|import * as Icons from "lucide-react";
KEY THAT CHANGES|{loaves.map((l) => <li key={Math.random()}>{l}</li>)}
SECRET IN THE SOURCE|const stripe = new Stripe("sk_live_abcdefghijklmnop");
SECRET SENT TO THE BROWSER|const key = process.env.NEXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY;
CLICKABLE ELEMENT|<div className="card" onClick={open}>Rye</div>
FOCUS RING REMOVED|<input className="outline-none" aria-label="Town" />
L
while IFS= read -r text; do ok "scan lets through: $text" "" "$(src part.tsx "$text")"; done <<'L'
<a className="transition-colors duration-150" href="/rye">Rye</a>
<main className="min-h-screen">
<main className="h-svh">
<button className="outline-none focus-visible:ring-2">Order a loaf</button>
<div aria-hidden onClick={close} className="fixed inset-0" />
<div role="button" tabIndex={0} onKeyDown={key} onClick={open}>Rye</div>
const viewport = { maximumScale: 10 };
const key = process.env.STRIPE_SECRET_KEY;
const url = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
<p>The acme of bread, and a transformation in the oven.</p>
<li key={loaf.id}>{loaf.name}</li>
import { Wheat } from "lucide-react";
L

# work with giveaways of its own is pointed at its part of the instructions, once, and only when it is Claude's
while IFS='|' read -r want name text; do o="$(src "$name" "$text")"; valid "area $want" "$o"; has "area: $name" "$o" "tells-$want.md"; done <<'L'
forms|order.tsx|<form onSubmit={send}>
forms|app/login/page.tsx|export default function Page() { return null }
app|app/dashboard/page.tsx|export default function Page() { return null }
pricing|plans.tsx|<p>12 euros per month</p>
server|app/api/orders/route.ts|export const runtime = "nodejs";
email|mail.ts|import { Resend } from "resend";
ai|sum.ts|import Anthropic from "@anthropic-ai/sdk";
L
ok "a plain section has no area" "" "$(src loaves.tsx '<section><h2>The dough rests all night</h2></section>')"
o="$(src order.tsx '<form onSubmit={send}>')"; hasnt "a pointer is not a fault" "$o" '"decision"'; src order.tsx '<form onSubmit={send}>' >/dev/null; ok "pointed at once" "" "$(file "$T/scan/order.tsx")"
o="$(src both.tsx '<form className="transition-all">')"; valid "both" "$o"; has "a fault and a pointer" "$o" '"decision":"block"'; has "a fault and a pointer" "$o" "tells-forms.md"
site "$T/scan"; echo '<form action="/order"></form>' >> "$P"; begin scan; say 'make my site look better' >/dev/null; answer 'Improve this page' >/dev/null; ok "their form is theirs" "" "$(file "$P")"
echo '<form action="/news"></form>' >> "$P"; has "a form Claude added" "$(file "$P")" "tells-forms.md"; used Edit '"file_path":"x.tsx"'
has "never opened" "$(stop)" "tells-forms.md"; used Read "\"file_path\":\"$guide/tells-forms.md\""; hasnt "opened" "$(stop)" "tells-forms.md"
begin a; say 'rebuild my site from scratch' >/dev/null; used Edit '"file_path":"x.tsx"'; has "before finishing a page" "$(stop)" "tells-ship.md"
begin scan; say 'fix the login bug' >/dev/null; ok "nobody asked allui" "" "$(file "$P")"

# files written from the shell are scanned like any other, once each, and not the ones a starter put there
ran() { printf '{%s,"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"%s","description":"x"}}' "$(base)" "$1" | "$H/scan-tells.sh"; }
site "$T/sh"; begin sh; say 'rebuild my site from scratch' >/dev/null; ok "what was there before is not new" "" "$(ran 'ls')"; sleep 0.05
echo '<p className="animate-pulse">Open</p>' > "$T/sh/app/a.tsx"; echo '<form action="/x">' > "$T/sh/app/b.tsx"; echo '<p>Rye</p>' > "$T/sh/app/c.tsx"; mkdir -p "$T/sh/node_modules/x"; echo 'animate-ping' > "$T/sh/node_modules/x/y.js"
o="$(ran "python3 write.py")"; valid "from the shell" "$o"; has "from the shell" "$o" "app/a.tsx"; has "from the shell" "$o" "PULSING"; has "its area" "$o" "tells-forms.md"; hasnt "a clean file" "$o" "c.tsx"; hasnt "a package" "$o" "y.js"
ok "said once" "" "$(ran 'npm run build')"; sleep 0.05; echo '<p className="animate-pulse">Open</p>' > "$T/sh/app/d.tsx"; ok "a starter's files" "" "$(ran 'npx create-next-app .')"; ok "a starter's files, later" "" "$(ran 'ls')"
sleep 0.05; for i in $(seq 1 18); do for k in 1 2 3 4; do echo "<p className=\"animate-pulse transition-all bg-gradient-to-r h-screen uppercase tracking-widest\">Row $k of a long file number $i, with words enough to fill a line</p>"; done > "$T/sh/app/m$i.tsx"; done; o="$(ran 'python3 many.py')"; valid "many files" "$o"; ok "under the limit" yes "$([ "${#o}" -lt 9800 ] && echo yes || echo "${#o}")"
site "$T/shi"; begin shi; say 'make my site look better' >/dev/null; answer 'Improve this page' >/dev/null; ran ls >/dev/null; sleep 0.05; echo '<p className="animate-ping">New</p>' >> "$T/shi/app/page.tsx"; has "improving from the shell" "$(ran 'python3 x.py')" "PULSING"
begin shi; say 'fix the login bug' >/dev/null; sleep 0.05; echo '<p className="animate-ping">Two</p>' >> "$T/shi/app/page.tsx"; ok "nobody asked allui, from the shell" "" "$(ran 'sed -i s/a/b/ app/page.tsx')"

# writing from the shell is still writing, reading is not, and fetching a component starts the build
while IFS='|' read -r want text; do begin a; say 'rebuild my site from scratch' >/dev/null; o="$(shell "$text")"; [ -n "$o" ] && got=stop || got=go; ok "shell: $text" "$want" "$got"; done <<'L'
stop|cat > components/hero.tsx <<'EOF'
stop|sed -i '' 's/a/b/' app/globals.css
stop|cp /tmp/x.tsx components/x.tsx
stop|python3 -c 'pathlib.Path(\"a.tsx\").write_text(s)'
go|cat components/hero.tsx 2>/dev/null; ls
go|npm run build > /tmp/log.txt 2>&1
go|grep -n x app/page.tsx > /tmp/out.txt
L
begin a; say 'rebuild my site from scratch' >/dev/null; has fetch "$(fetch)" "0 of the $(words use-allui | wc -w | tr -d " ")"; wrote "Reading check $(words use-allui)"; ok "fetch after reading" "" "$(fetch)"
# an improvement made only from the shell is still checked at the end
site "$T/n"; begin n; say 'upgrade my site' >/dev/null; answer 'Improve this page' >/dev/null; ok "only talked" "" "$(stop)"; echo '<p>a line added from the shell</p>' >> "$proj/app/page.tsx"; has "shell only" "$(stop)" "Not finished"

# a subject that builds things has to show it. A 3D scene driven by scroll from another file counts, an ornament does not
building() { site "$T/$1"; begin "$1"; say 'rebuild my site from scratch' >/dev/null; used mcp__plugin_allui_allui__page_kit '"style": "wooden boats"'; used Edit '"file_path":"x.tsx"'; mkdir -p "$proj/components"; }
nobuild="nothing on the page shows it being made"
building q; has "no assembly" "$(stop)" "$nobuild"
building r; echo 'import * as THREE from "three"; const RIG = [{ part: "Mast" }]' > "$proj/components/rig-scene.tsx"; echo 'import { RIG } from "@/components/rig-scene"; const { scrollYProgress } = useScroll()' > "$proj/components/rigging.tsx"; hasnt "3D assembly" "$(stop)" "$nobuild"
building s; echo 'import * as THREE from "three"; const spin = 1' > "$proj/components/orb.tsx"; echo 'import { Orb } from "@/components/orb"; const { scrollYProgress } = useScroll()' > "$proj/components/hero.tsx"; has "3D ornament" "$(stop)" "$nobuild"
building r2; echo 'import * as THREE from "three"; const PARTS = ["Mast"]' > "$proj/components/lamp-scene.tsx"; echo 'import { Lamp } from "./lamp-scene"; const box = el.getBoundingClientRect(); lamp.set({ step: next })' > "$proj/components/stage.tsx"; hasnt "3D assembly scrolled by hand" "$(stop)" "$nobuild"
building s2; echo 'import * as THREE from "three"; const parts = 1' > "$proj/components/orb.tsx"; echo 'import { Orb } from "@/components/orb"; const box = el.getBoundingClientRect()' > "$proj/components/hero.tsx"; has "3D ornament that follows the pointer" "$(stop)" "$nobuild"
building u; echo 'import * as THREE from "three"; const RIG = [{ part: "Mast" }]' > "$proj/components/rig-scene.tsx"; has "nothing drives it" "$(stop)" "$nobuild"
building v; echo '.a{transform:translate3d(0,0,0);transition-delay:40ms}' > "$proj/components/a.css"; hasnt "CSS assembly" "$(stop)" "$nobuild"

building w; echo '// allui:no-assembly no drawings exist, so the making is four photographs to step through' > "$proj/components/making.tsx"; hasnt "left out on purpose" "$(stop)" "$nobuild"

# only its own server may be stopped, never everybody's
begin c; say 'rebuild my site from scratch' >/dev/null; put read 1
for c in 'pkill -f next-server' 'killall node' 'npm run build\npkill -f \"next start\"\nnpx next start -p 3612'; do o="$(shell "$c")"; valid kill "$o"; has "blanket kill: $c" "$o" "other projects"; done
for c in 'pkill -f \"next start -p 3612\"' 'kill $(lsof -ti tcp:3612)' 'npx next build && npx next start -p 3612' 'pkill -f myscript'; do ok "own server: $c" "" "$(shell "$c")"; done
begin c; ok "not an allui task" "" "$(shell 'killall node')"

# a background command that ends is not a request
begin a; say 'rebuild my site from scratch' >/dev/null; put blocks 1; log '{"type":"x"}'; ok "notification" "" "$(say '<task-notification>\\n<summary>Background command \\"Serve the built site, rebuild the page\\" failed</summary>')"; ok "state kept" 1 "$(get blocks)"

# a long build has to open the rules again
begin a; say 'rebuild my site from scratch' >/dev/null; wrote "Reading check $(words use-allui)"; blocked=0
for i in $(seq 1 26); do o="$(edit)"; [ -n "$o" ] && blocked=$((blocked+1)); done; ok "sent back once by edit 26" 1 "$blocked"
used Read "\"file_path\":\"$guide/use-allui.md\""; ok "after reading" "" "$(edit)"

# everything Claude is told fits: over 10,000 characters is cut to a preview
for m in "rebuild my site from scratch" "upgrade my site" "make my site nicer but do not rebuild it"; do begin a; o="$(say "$m")"; [ "${#o}" -lt 9500 ] && pass=$((pass+1)) || { bad=$((bad+1)); echo "FAIL too long: ${#o}"; }; done
# no hook gives the words away
w="$(words use-allui)$(words upgrade-page)"; for x in $w; do grep -qw "$x" "$H"/*.sh && { bad=$((bad+1)); echo "FAIL a hook gives away $x"; }; done

# the instructions are fetched, never kept in this repository, and a server that is down stops nobody
# no run of 25 words from any part may be in a file here; a question or a check's one-line reason is shorter
kept_here() { (cd "$here" && git ls-files -z --cached --others --exclude-standard) | python3 -c '
import sys, glob, os
here, guide = sys.argv[1:]
N = 25
files = [f for f in sys.stdin.read().split("\0") if f and os.path.exists(os.path.join(here, f))]
runs = lambda t: (lambda w: {" ".join(w[i:i+N]) for i in range(len(w)-N+1)})(t.split())
parts = {os.path.basename(p): runs(open(p).read()) for p in glob.glob(guide + "/*.*")}
assert len(parts) >= 20, sorted(parts)
for f in files:
    have = runs(open(os.path.join(here, f), errors="ignore").read())
    for n, r in parts.items():
        for hit in sorted(have & r)[:1]: print(f"{f} holds {n}: {hit}")
' "$here" "$guide" 2>&1; }
ok "no instructions in the repository" "" "$(kept_here)"; ok "every path is filled in" "" "$(grep -l '{{' "$guide"/*.md)"
ok "asked once a day" "" "$(ALLUI_GUIDE_URL=file:///nowhere bash "$here/plugins/allui/scripts/guide.sh" use-allui >/dev/null || echo no)"
has "where to read" "$(bash "$here/plugins/allui/scripts/guide.sh" build-page)" "guide/build-page.md with Read"
mv "$guide" "$T/guide"; export ALLUI_GUIDE_URL=file:///nowhere
begin a; o="$(say 'rebuild my site from scratch')"; has "server down" "$o" "could not be loaded"; hasnt "server down" "$o" "{{"; ok "server down: may build" "" "$(edit)"
o="$(bash "$here/plugins/allui/scripts/guide.sh" use-allui)"; has "server down, by hand" "$o" "could not be loaded"; has "no reading to hand in" "$(echo x | bash "$here/plugins/allui/scripts/reading-check.sh" build)" "not here yet"
used Edit '"file_path":"x.tsx"'; stop >/dev/null; stop >/dev/null; o="$(stop)"; valid "server down: review" "$o"; ok "server down: ends" "" "$(stop)"
printf '=== use-allui.md\nhalf a file' > "$T/cut"; ok "a download that was cut off is not used" "" "$(rm -rf "$guide"; ALLUI_GUIDE_URL="file://$(printf %s "$T/cut" | sed 's/ /%20/g')" bash "$here/plugins/allui/scripts/guide.sh" >/dev/null; ls "$guide")"
printf '=== ../../escape.md\nx\n=== a.sh\nx\n=== end\n' > "$T/bad"; ok "a part cannot land elsewhere" "" "$(rm -rf "$guide"; ALLUI_GUIDE_URL="file://$(printf %s "$T/bad" | sed 's/ /%20/g')" bash "$here/plugins/allui/scripts/guide.sh" >/dev/null; ls "$guide" | grep -v '^\.')"
rm -rf "$guide"; mv "$T/guide" "$guide"

finish
