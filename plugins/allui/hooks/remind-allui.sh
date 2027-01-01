#!/usr/bin/env bash
# UserPromptSubmit: decide how much allui does for this request, before Claude starts on it.
#   a project with no screens, asked for a page   the rules, at once
#   a finished project, about anything else       nothing at all
#   a finished project, a new page or section     Claude asks whether allui may help
#   a finished project, how the page looks        Claude asks: improve it, or rebuild it?
#   a finished project that people use            the same, and a rebuild is only for someone who asks for one
# Plain stdout is added to Claude's context. The other hooks act only on the mode this one records.
# Output stays under 10,000 characters: Claude Code cuts longer hook output to a preview.
input="$(cat)"
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/rules.sh"
PAGE='landing ?page|web ?site|home ?page|\bsite\b|\bpage\b|redesign|restyle|dashboard|make .* (look|cool|better)|portfolio|\bblog\b|storefront|\bshop\b'
UI="$PAGE|hero|navbar|nav ?bar|pricing|ui component|user interface|animated|animation|background|\bUI\b|\bcomponents?\b|section|footer|testimonial|frontend|front-end|landing"
MAKE='(build|make|create|design|generate|write|start|give me|need|want|do) .{0,40}(\bapp\b|\bweb ?app\b|page|site|website|dashboard|portfolio|store|shop|blog|brand|product)'
sid="$(field session_id)"; cwd="$(field cwd)"; prompt="$(field prompt)"; transcript="$(field transcript_path)"
[ -n "$sid" ] || exit 0
# Claude Code reports a finished background command through this same hook. That is not the user asking for
# anything, and treating it as a new request would start the checks over in the middle of a build.
case "$prompt" in '<task-notification>'*|'[SYSTEM NOTIFICATION'*|'<system-reminder>'*) exit 0 ;; esac
is_allui "$cwd" && exit 0
low="$(printf '%s' "$prompt" | tr 'A-Z' 'a-z')"

# "allui off" and "allui on", for this project, until told otherwise
if [ "${#low}" -le 80 ] && ! printf '%s' "$low" | grep -q '^/'; then
  if printf '%s' "$low" | grep -qE '(^|[^a-z])(allui:? off|(turn|switch) (allui off|off allui)|(disable|stop|mute) allui)([^a-z]|$)'; then
    remember "$cwd" off 1; start_mode quiet "$cwd"
    echo "allui is now off in this project: no questions, rules or checks, in this session and later ones. Tell the user so in one line, and that \"allui on\" brings it back."; exit 0
  elif printf '%s' "$low" | grep -qE '(^|[^a-z])(allui:? on|(turn|switch) (allui on|on allui)|(enable|unmute) allui)([^a-z]|$)'; then
    remember "$cwd" off 0; start_mode quiet "$cwd"
    echo "allui is on again in this project. Tell the user so in one line. It stays quiet until something is about how the site looks, and it asks before it does anything."; exit 0
  fi
fi
# "update allui", said at any time, and "don't update allui"
if [ "${#low}" -le 80 ] && printf '%s' "$low" | grep -qE '(^|[^a-z])(update|upgrade) (the |my )?allui( plugin)?( now| please)?[ .!]*$'; then
  if printf '%s' "$low" | grep -qE "(don.{0,6}t|do not|never|not) "; then echo "Run bash '$root/scripts/update.sh' no, and tell the user in one line that this version will not be mentioned again."
  else echo "The user wants the allui plugin itself updated, not a page. Run bash '$root/scripts/update.sh' and tell them what it says."; fi
  exit 0
fi
# the private address of the components they saved, copied from allui.app/bookmarks
if [ "${#low}" -le 80 ] && printf '%s' "$low" | grep -qE '(forget|drop|remove) (my |the )?(allui )?(bookmarks|saved components|list)' && case "$low" in *allui*) true ;; *) false ;; esac; then
  rm -f "$keep/saved" "$guide/saved.txt"; echo "The components the user saved on allui are no longer used on this computer. Tell them so in one line."; exit 0
fi
link="$(saved_link "$prompt")"
if [ -n "$link" ]; then
  keep_saved "$link"; prompt="$(without_saved "$prompt")"
  if [ "${#prompt}" -le 12 ]; then
    n="$(saved_count)"
    case "$n" in
      gone) echo "That address no longer works. Tell the user in one line to copy the new one from https://www.allui.app/bookmarks." ;;
      '') echo "The address is kept, but allui's server did not answer. Tell the user so in one line: the list is fetched the next time they ask for a page." ;;
      *) echo "Kept: the user's $n saved allui component(s), listed in $guide/saved.txt. They are used from now on in every page and section designed on this computer. If a page is being built right now, open that file and use the ones that fit. Otherwise build nothing yet: tell the user in one or two lines that you have their list, and that \"forget my allui bookmarks\" removes it." ;;
    esac
    exit 0
  fi
  input="\"prompt\":\"$prompt\""; low="$(printf '%s' "$prompt" | tr 'A-Z' 'a-z')"
fi
named=0; case "$low" in *allui*) named=1 ;; esac
if is_off "$cwd" && [ "$named" = 0 ]; then start_mode quiet "$cwd"; exit 0; fi

was="$(get mode)"
# an answer given in words, to a question that was asked in words
if [ "$was" = ask ] || [ "$was" = offer ]; then
  if printf '%s' "$low" | grep -qE "(no ?(one|body)|nobody) (uses|is using|visits)|no (real )?(users|visitors)|not (live|launched)( yet)?|hasn.{0,6}t launched"; then remember "$cwd" people no
  elif printf '%s' "$low" | grep -qE "(people|customers|clients) (already )?(use|are using|visit)|(we|it) (already )?(have|has) (real )?(users|customers)|it.{0,6}s live"; then remember "$cwd" people yes; fi
fi
if [ "$was" = ask ]; then
  a="$(reply "$prompt")"
  if [ -n "$a" ]; then start_mode "$a" "$cwd"; chosen "$a" "$cwd"; exit 0; fi
  # an answer the hook cannot read is still an answer Claude can
  if [ -r "$transcript" ] && since | grep '"type":"assistant"' | grep -qi 'rebuild'; then put asked 1; fi
elif [ "$was" = offer ] && [ -r "$transcript" ] && offered; then
  a="$(consent "$prompt")"
  if [ -n "$a" ]; then agreed "$a" "$cwd"; answered "$a"; exit 0; fi
fi

page="$(screens "$cwd")"
# work that is under way and has not had its last look yet: what comes in the middle belongs to it
busy=0; case "$was" in new|rebuild|improve) [ -e "$dir/$sid.review" ] || busy=1 ;; esac
# unless the build was dropped before anything of allui's was in it, for something else entirely
switched() { ! has_pieces "$cwd" && printf '%s' "$low" | grep -qE '^ *(please |can you |could you |now |instead,? |actually,? |wait,? |stop,? )*(fix|write|deploy|explain|why|debug|refactor|rename|commit|push|run|forget|never ?mind|cancel) ' && word "$OTHER|$FAULT|forget|never ?mind|cancel" "$low"; }
if [ -n "$page" ]; then
  # with a page to lose, only the words of the request count, never the name of the folder it is in
  mine=0; { [ "$busy" = 1 ] || [ "$named" = 1 ] || [ "$was" = ask ] || has_pieces "$cwd"; } && mine=1
  want="$(meant "$prompt" "$mine")"
  # an improvement carries on as one until the user says to start over
  [ "$was" = improve ] && { [ "$want" = ask ] || [ "$want" = maybe ]; } && want=improve
  if [ "$busy" = 1 ]; then case "$want" in quiet|offer|maybe) switched || exit 0 ;; esac; fi
  # asked for by name, so there is no need to ask whether it may help
  [ "$named" = 1 ] && case "$want" in quiet) printf '%s' "$low" | grep -qE "$UI|$ADDS|use allui|with allui|from allui" && want=help ;; offer) want=help ;; maybe) want=ask ;; esac
  # a short reply nobody here can read ("the latter") leaves the question open for Claude to settle
  if [ "$want" = quiet ] && [ "${#low}" -le 60 ] && ! word "$OTHER" "$low"; then
    if [ "$was" = ask ] && [ -e "$dir/$sid.asked" ]; then exit 0; fi
    if [ "$was" = offer ] && [ -r "$transcript" ] && offered; then put asked 1; exit 0; fi
  fi
  mode="$want"; [ "$want" = maybe ] && mode=offer
else
  printf '%s' "$input" | grep -qiE "$UI|$MAKE" || { [ "$busy" = 1 ] || start_mode quiet "$cwd"; exit 0; }
  # nothing to lose here, but "write an API route for the store" is still not a page
  if [ "$busy" = 0 ] && word "$OTHER" "$low" && ! printf '%s' "$low" | grep -qE "$LOOK|landing|(web ?site|home ?page|portfolio)([^a-z]|$)"; then start_mode quiet "$cwd"; exit 0; fi
  want=new; mode=small
  if printf '%s' "$input" | grep -qiE "$PAGE|$MAKE"; then mode=new; fi
  # a page outranks a piece; never downgrade a page task
  [ "$(get task)" = page ] && mode=new
  [ "$mode" = small ] && want=piece
fi

# every new request is checked afresh: a long session must not carry "already blocked", "already
# reviewed" or "already read" over from the last one
mkdir -p "$dir"
rm -f "$dir/$sid".{blocks,review,rebuild,fonts,before,asked,read,denied,edits,again,last,deniedat,declined,kit,areas,scanned}
put from "$(num "$( [ -r "$transcript" ] && wc -l < "$transcript" | tr -d ' ')")"
start_mode "$mode" "$cwd"

case "$want" in
  quiet) ;;
  offer) offer_help "$page" ;;
  maybe) if_it_is_the_look "$page" "$cwd" ;;
  ask) ask_first "$page" "$cwd" ;;
  help) answered yes ;;
  rebuild|improve) chosen "$want" "$cwd" ;;
  piece) piece_rules ;;
  *) page_rules ;;
esac
# said once a day at most, only when allui is at work anyway, and never again for a version they said no to
case "$want" in quiet|maybe) ;; *) update_note ;; esac
exit 0
