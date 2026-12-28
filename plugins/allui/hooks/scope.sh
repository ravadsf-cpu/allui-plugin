#!/usr/bin/env bash
# How much allui does, and whether it may. Sourced by lib.sh.
# In a project with no screens a request for a page starts at once. In a finished one allui does nothing
# until the request is about how it looks, and then it asks. Two modes beside the ones in lib.sh:
#   offer  something new would be designed in a finished project, and nobody has said allui may help
#   help   they said yes: that one thing, in the project's own look
#   quiet  not about how it looks, or they said no. Files are still checked, and nothing is said.

# What is remembered about a project across sessions: "off", and whether people use it.
kept_in() { local top d; top="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$1")"; d="${CLAUDE_PLUGIN_DATA:-$HOME/.claude/allui}/projects"; printf '%s/%s' "$d" "$(printf '%s' "$top" | cksum | tr ' ' '-')"; }
recall() { cat "$(kept_in "$1").$2" 2>/dev/null; }
remember() { local f; f="$(kept_in "$1")"; mkdir -p "$(dirname "$f")"; printf '%s' "$3" > "$f.$2"; }
is_off() { [ "$(recall "$1" off)" = 1 ]; }

SKIP_DIRS='-name node_modules -o -name .?* -o -name dist -o -name build -o -name out -o -name coverage -o -name vendor -o -name Library -o -name __tests__ -o -name tests -o -name test -o -name stories -o -name emails'
# The first screen in the project, wherever it is kept. existing_page knows the usual names; an app can
# also keep its screens in src/views or templates, and missing those once meant treating it as empty.
screens() {
  local f; f="$(existing_page "$1")"; [ -n "$f" ] && { printf '%s\n' "$f"; return; }
  [ -n "$1" ] && [ -d "$1" ] && [ "$1" != "/" ] && [ "$1" != "$HOME" ] || return 0
  set -f
  find "$1" -maxdepth 8 \( $SKIP_DIRS -o -path '*/components/ui' \) -prune -o -type f -size +0 \
    \( -name '*.tsx' -o -name '*.jsx' -o -name '*.vue' -o -name '*.svelte' -o -name '*.astro' -o -name '*.html' -o -name '*.erb' -o -name '*.blade.php' -o -name '*.hbs' -o -name '*.ejs' -o -name '*.twig' -o -name '*.dart' -o -name '*.swift' \) -print 2>/dev/null |
  grep -viE '/(welcome|hello-?world|the-?welcome|welcomeitem|icon[a-z]*|layout|\+layout|main|_app|_document|providers?|index|_index|page|\+page|app|package|error|not-found|loading)\.[a-z.]+$' | head -40 |
  while IFS= read -r f; do
    [ "$(wc -c < "$f" | tr -d ' ')" -ge 200 ] || continue
    case "$f" in *.swift) grep -q 'some View' "$f" || continue ;; *.dart) grep -q 'Widget build' "$f" || continue ;; *.tsx|*.jsx) grep -qE '<[A-Za-z]' "$f" || continue ;; esac
    printf '%s\n' "$f"; break
  done
  set +f
}

# Signs that people already use this. A project cannot say how many, so this names what it found, and two
# signs are enough to be careful. It reads file names, dependencies and schemas, never an .env file.
people() {
  local said deps="" out="" n=0 f; said="$(recall "$1" people)"
  [ "$said" = no ] && return 0
  [ "$said" = yes ] && { echo "you said people use it"; return; }
  [ -d "$1" ] || return 0
  add() { n=$((n + 1)); out="$out${out:+, }$1"; }
  for f in .vercel/project.json .netlify/state.json CNAME public/CNAME static/CNAME fly.toml render.yaml Procfile wrangler.toml .firebaserc; do [ -e "$1/$f" ] && { add "it is set up to be published ($f)"; break; }; done
  deps="$(find "$1" -maxdepth 4 \( -name node_modules -o -name '.?*' -o -name vendor \) -prune -o -type f \( -name package.json -o -name requirements.txt -o -name pyproject.toml -o -name Gemfile -o -name composer.json \) -print0 2>/dev/null | xargs -0 cat 2>/dev/null | head -c 400000)"
  sign() { printf '%s' "$deps" | grep -qiE "$1"; }
  if sign '"(next-auth|@auth/[a-z-]+|@clerk/[a-z-]+|better-auth|lucia|passport|firebase|@supabase/(ssr|auth-[a-z-]+))"|devise|allauth|laravel/(breeze|jetstream|sanctum)' ||
     find "$1" -maxdepth 6 \( -name node_modules -o -name '.?*' \) -prune -o -type f \( -name '*.prisma' -o -name 'schema.*' -o -name '*.sql' \) -print0 2>/dev/null | xargs -0 grep -liE 'model User |table[^a-z]+(if not exists )?["`(]*(public"?\.)?"?users' 2>/dev/null | grep -q .; then add "it has user accounts"; fi
  sign 'stripe|paddle|lemonsqueezy|polar-sh|braintree|razorpay' && add "it takes payments"
  sign 'posthog|@vercel/analytics|plausible|mixpanel|amplitude|@sentry/|segment/analytics|react-ga|fathom-client' && add "it measures visitors or errors"
  [ "$(num "$(git -C "$1" rev-list --count HEAD 2>/dev/null)")" -ge 150 ] && add "it has a long history"
  [ "$n" -ge 2 ] && printf '%s\n' "$out"
  return 0
}

# Words that are about how something looks, words that could be, and words that are about anything else.
LOOK="redesign|re-?styl|restyle|makeover|facelift|glow ?up|revamp|(make|look|looks|more|much) [^.]{0,40}prett(y|ier)|prettier (page|site|website|design|layout)|more beautiful|beautiful (page|site|website|design|hero|landing)|ugly|boring|bland|cooler|(a|some|more|really|super|it|this|page|site) cool([^a-z]|\$)|sleek|fancier|gorgeous|aesthetic|vibe|visually|visuals|(add|more|an?|some|with|cool|nice) ([a-z]+ )?animat(ed|ion|ions)|animate |nicer|polish (it|this|the|my|up|our)|premium (look|feel|design)|(^|[^a-z])(the|my|this|its|our|better|new|nice|good) (design|look|ui)([^a-z]|\$)|design (me |us )?(an? |the |my )|(make|get|want|need|have) [^.]{0,40} look( |\$)|looks? (more |a (bit|little) |much |so |really |way |kind of |very |too |pretty )*(better|nicer|bad|cheap|plain|modern|professional|generic|old|dated|unprofessional|empty|flat|stiff)"
MAYBE='upgrad|improv|enhanc|better|refresh|overhaul|modern|level up|next level|amazing|professional|generic'
OTHER='bugs?|crash(es|ed|ing)?|errors?|fail(s|ed|ing|ure)?|slow(er|ly)?|fast(er)?|performance|speed|latency|loads?( |$)|optimi[sz]e|tests?|testing|csv|exports?|imports?|api|endpoint|webhook|cron|jobs?|queue|e-?mails?|sms|deploy(s|ed|ing|ment)?|vercel|netlify|hosting|https|ssl|dns|docker|database|sql|quer(y|ies)|migrat[a-z]*|schema|index(es|ing)?|auth|log(ged)? ?(in|out)|sessions?|tokens?|stripe|billing|refactor|rename|types?|typescript|lint|dependenc(y|ies)|packages?|env|config|seo|sitemap|analytics|explain|cache|caching|security|commit|push|merge|branch|pull request|readme|translat[a-z]*|locali[sz][a-z]*|backend|server|python|rust|golang|java|kotlin|(to|v|version) ?(next|react|vue|node|tailwind)?[ .-]*v?[0-9]+(\.[0-9]+)*'
ADDS='(add|create|build|make|put|insert|need|want|give me) (me |in )?((an?|another|some|new|the new) )+([a-z-]+ ){0,3}(section|hero|nav ?bar|footer|header|banner|testimonials?|pricing|faq|gallery|carousel|background|animation|cards)([^a-z]|$)'
# somebody reporting a fault wants it mended, however visual the thing that broke
FAULT='bugs?|broken|crash(es|ed|ing)?|errors?|fix|debug|fail(s|ed|ing)?|(does|is)n.{0,6}t (work|show|load|submit|open)[a-z]*|not (working|showing|loading)'
word() { printf '%s' "$2" | grep -qE "(^|[^a-z])($1)([^a-z]|\$)"; }

# What a request means for a finished project: quiet, offer, maybe, ask, improve or rebuild.
#   ask    the whole look is meant: improve or rebuild?       maybe  "improve it": only Claude can tell what "it" is
#   offer  one new or restyled thing: may allui help?
meant() { # prompt, 1 if allui was already at work here
  local p c look=0 maybe=0 other=0 whole=0 part=0
  p="$(printf '%s' "$1" | tr 'A-Z' 'a-z' | sed 's/\\n/ /g')"; c="$(classify "$1")"
  case "$p" in /allui:*|/build-page*|/upgrade-page*) [ "$c" = small ] && c=offer; [ "$c" = addpage ] && c=offer; echo "$c"; return ;; esac
  printf '%s' "$p" | grep -qE "$LOOK" && look=1
  printf '%s' "$p" | grep -qE "(^|[^a-z])($MAYBE)" && maybe=1
  word "$OTHER" "$p" && other=1; word "$WHOLE" "$(printf '%s' "$p" | sed -E 's/(^|[^a-z])design (me |us )?(an?|the|some) /\1/')" && whole=1; word "$PART" "$p" && part=1
  [ "$c" = addpage ] && { echo offer; return; }
  case "$c" in
    rebuild) # "rebuild the app" can mean compile it, and "from scratch" can be about anything
      if printf '%s' "$p" | grep -qE 'scratch|over|fresh|again|brand[- ]new|scrap|redo|remake|different|new' && [ "$other" = 0 ] && { [ "$whole" = 1 ] || [ "$look" = 1 ] || [ "$2" = 1 ]; }; then echo rebuild
      elif [ "$look" = 1 ]; then echo ask; elif [ "$2" = 1 ] && [ "$other" = 0 ]; then echo ask
      elif [ "$other" = 1 ] && [ "$whole" = 0 ]; then echo quiet; else echo maybe; fi; return ;;
    improve) if [ "$look" = 1 ] || { [ "$whole" = 1 ] && [ "$maybe" = 1 ] && [ "$other" = 0 ]; }; then echo improve; else echo quiet; fi; return ;;
    ask)
      [ "$other" = 1 ] && [ "$whole" = 0 ] && { echo quiet; return; }
      if [ "$look" = 1 ]; then echo ask; return; fi
      [ "$other" = 1 ] && { echo quiet; return; }
      if [ "$whole" = 1 ] || [ "$2" = 1 ]; then echo ask; return; fi
      printf '%s' "$p" | grep -qE '(^|[^a-z])(it|this|that|everything)([^a-z]|$)|^ *(upgrade|improve|redesign) *$' && echo maybe || echo quiet; return ;;
  esac
  word "$FAULT" "$p" && { echo quiet; return; }
  [ "$look" = 1 ] && [ "$part" = 0 ] && { [ "$whole" = 1 ] || { [ "$other" = 0 ] && word 'it|this|that|everything' "$p"; }; } && { echo ask; return; }
  [ "$other" = 1 ] && [ "$part" = 0 ] && { echo quiet; return; }
  # one named part: a change that was spelled out is just made, and an open one or a new section is worth offering help with
  if [ "$look" = 1 ] || printf '%s' "$p" | grep -qE "$ADDS"; then
    if [ "$other" = 1 ] && [ "$look" = 0 ]; then echo quiet; else echo offer; fi; return
  fi
  if [ "$part" = 1 ] && [ "$maybe" = 1 ] && [ "$other" = 0 ]; then echo offer; return; fi
  echo quiet
}
# allui's own pieces are in the project, so "upgrade it" most likely means the page.
has_pieces() { grep -rqlE --include='*.tsx' --include='*.jsx' --include='*.ts' --include='*.js' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist 'allui\.(vercel\.)?app/c/' "$1" 2>/dev/null; }

# yes, no or never, to "want allui to help?", in words. Only read once Claude has asked.
offered() { since | grep '"type":"assistant"' | grep -qi 'allui'; }
consent() {
  local p; p="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"; [ "${#p}" -le 200 ] || return 0
  if printf '%s' "$p" | grep -qE '(^|[^a-z])never([^a-z]|$)|(not|off) (in|for|on) this project|stop asking|don.{0,6}t ask'; then echo never
  elif printf '%s' "$p" | grep -qE "^ *(no|nah|nope|2|b)([^a-z0-9]|\$)|without allui|keep it plain|not this time|don.{0,6}t (use|need)"; then echo no
  elif printf '%s' "$p" | grep -qE '^ *(yes|yeah|yep|yup|ya|sure|ok|okay|please|go|do it|1|a)([^a-z0-9]|$)|use allui|with allui|sounds good'; then echo yes; fi
}
# Before a page is replaced, the old one is put on a branch of its own, unsaved changes included. Nothing in
# the working folder moves. Prints the branch, or nothing when there is no history to keep it in.
keep_old() {
  local at name; git -C "$1" rev-parse -q --verify HEAD >/dev/null 2>&1 || return 0
  at="$(git -C "$1" stash create 2>/dev/null)"; [ -n "$at" ] || at=HEAD
  name="before-allui-$(date +%Y%m%d-%H%M%S)"; git -C "$1" branch "$name" "$at" >/dev/null 2>&1 && printf '%s' "$name"
}
# What the file check saw while it was keeping quiet, for the next time the user is asked something.
noticed() { [ -s "$dir/$sid.noticed" ] || return 0; cut -f2- "$dir/$sid.noticed" | tr ';' '\n' | grep . | sort | uniq -c | sort -rn | head -4 | sed -E 's/^ *[0-9]+ +//' | paste -sd, - | sed 's/,/, /g'; }
