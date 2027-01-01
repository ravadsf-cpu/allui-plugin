#!/usr/bin/env bash
# Shared by the hooks. One request is in one mode, kept in $dir/$sid.mode:
#   ask      a page already exists and nobody has said whether to improve it or replace it
#   improve  keep the page, add components where they fit
#   rebuild  the user chose a new design
#   new      there is no page yet, or this is a further page beside the others
#   small    one named part of an existing page
#   offer, help, quiet: see scope.sh
# $sid.from is the transcript line the request started on, so evidence from an earlier request never counts.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dir="${TMPDIR:-/tmp}/allui-guard"
field() { printf '%s' "$input" | grep -oE "\"$1\" *: *\"([^\"\\\\]|\\\\.)*\"" | head -1 | sed -E "s/^\"$1\" *: *\"//; s/\"$//"; }
num() { case "$1" in ''|*[!0-9]*) echo 0 ;; *) echo "$1" ;; esac; }
get() { cat "$dir/$sid.$1" 2>/dev/null; }
put() { mkdir -p "$dir"; printf '%s' "$2" > "$dir/$sid.$1"; }
since() { tail -n "+$(( $(num "$(get from)") + 1 ))" "$transcript" 2>/dev/null; }
json() { awk 'BEGIN{ORS="\\n"} {gsub(/\\/,"\\\\"); gsub(/"/,"\\\""); gsub(/\t/,"  "); print}'; }

# Working on allui itself is not a request to build a page from the catalogue.
is_allui() { [ -f "$1/src/lib/mcp/server.ts" ] || [ -f "$1/.claude-plugin/plugin.json" ] || [ -f "$1/plugins/allui/.claude-plugin/plugin.json" ]; }

# The first page already in the project that is more than a framework's starter. Prints its path, or nothing.
existing_page() {
  [ -n "$1" ] && [ -d "$1" ] && [ "$1" != "/" ] && [ "$1" != "$HOME" ] || return 0
  local depth=4 f
  if [ -f "$1/package.json" ] || [ -d "$1/.git" ] || [ -f "$1/index.html" ]; then depth=7; fi
  find "$1" -maxdepth "$depth" \( -name node_modules -o -name '.?*' -o -name dist -o -name build -o -name out -o -name coverage -o -name vendor -o -name Library \) -prune -o -type f \
    \( -name 'page.tsx' -o -name 'page.jsx' -o -name 'page.js' -o -name 'page.ts' -o -name 'page.mdx' -o -name 'index.html' -o -name 'App.tsx' -o -name 'App.jsx' -o -name 'App.js' -o -name 'App.vue' -o -name 'App.svelte' -o -name '+page.svelte' -o -name 'index.astro' -o -name 'index.vue' -o -name '_index.tsx' -o -path '*/pages/index.*' \) -print 2>/dev/null | head -40 |
  while IFS= read -r f; do
    [ "$(wc -c < "$f" | tr -d ' ')" -ge 200 ] || continue
    grep -qE 'To get started, edit|Get started by editing|and save to (test HMR|reload)|Vite \+ (React|Vue|Svelte)|Welcome to (SvelteKit|Astro|Nuxt)|NuxtWelcome|<Welcome ?/>|You did it!' "$f" && continue
    # the empty shell a bundler mounts into is not a page
    case "$f" in *.html) grep -qE '<div id="(root|app)"> *</div>|%sveltekit' "$f" && continue ;; esac
    printf '%s\n' "$f"; break
  done
}

# What a request about an existing page asks for: rebuild, improve, ask, addpage or small.
# "Upgrade", "improve", "better" and "redesign" are all ask: one tester said upgrade and lost the page.
PART='hero|nav ?bar|navigation|nav|footer|header|buttons?|cards?|sections?|pricing|testimonials?|form|modal|menu|logo|icons?|fonts?|colou?rs?|headline|title|images?|table|tabs?|sidebar|background|text|copy|typos?|links?|animations?|cursor|spacing|padding|bug|error'
WHOLE='pages?|site|web ?site|home ?page|landing|web ?app|app|portfolio|dashboard|blog|store|shop|everything|whole|ui|design|frontend'
classify() {
  local p; p="$(printf '%s' "$1" | tr 'A-Z' 'a-z' | sed 's/\\n/ /g')"
  has() { printf '%s' "$p" | grep -qE "$1"; }
  local cmd=0; has '^ */?(allui:)?(build|upgrade)-page' && cmd=1
  p="$(printf '%s' "$p" | sed -E 's#^ */?(allui:)?(build|upgrade)-page##')"
  local part=0 whole=0
  has "(^|[^a-z])($PART)([^a-z]|$)" && part=1
  has "(^|[^a-z])($WHOLE)([^a-z]|$)" && whole=1
  local scratch='from scratch|start(ing)? over|start (fresh|again)|brand[- ]new (page|site|website|design|landing|look)|scrap (it|this|that|the)|(complete|total|entire)(ly)? (new|different) (page|site|website|design|look)'
  local again='(rebuild|redo|re-do|remake) (it|this|that|everything|(the|my|this|our) ([a-z]+ ){0,2}(page|site|website|app|design|ui|homepage))'
  if has "(don.{0,6}t|do not|never|without|rather than|instead of|no need to) ([a-z]+ ){0,3}(rebuil|redo|re-do|remak|from scratch|start(ing)? (over|again|fresh)|replac|redesign)|not (a |to )?(rebuil|replac|redesign|from scratch)"; then echo improve; return; fi
  if has "$scratch|$again"; then
    if [ "$part" = 1 ] && [ "$whole" = 0 ] && ! has '(it|this|that|everything) from scratch'; then echo small; return; fi
    if has 'upgrad|improv|enhanc' && ! has "$scratch"; then echo ask; return; fi
    echo rebuild; return
  fi
  if has 'keep (the|my|this|that|our)( [a-z]+){0,2} (layout|design|page|site|structure|look|style)|leave (the|my) (layout|design|page|structure)|(^|[^a-z])(just|only) (polish|improve|enhance|upgrade|add)' && [ "$part$whole" != 10 ]; then echo improve; return; fi
  if printf '%s' "$p" | grep -oE '(add|create|make|build|need|want) (me )?(a|an|another|one more) ([a-z-]+ ){0,3}page' | grep -qvE ' (to|on|in|for|of|behind) |landing|home|web|new page'; then echo addpage; return; fi
  [ "$cmd" = 1 ] && { echo ask; return; }
  # "add a cool background to the page" names its part and what to do with it
  [ "$part" = 1 ] && has '^ *(please |can you |could you )?(add|put|insert|fix|change|remove|move|swap|replace) ' && { echo small; return; }
  local made; made="$(printf '%s' "$p" | grep -oE '(build|make|create|design|generate|write|give me|need|want) (me |us )?(an? |the |my |our )?([a-z-]+ ){0,4}(page|site|website|homepage|dashboard|portfolio|store|shop|blog|app)([^a-z]|$)' | head -1)"
  if [ -n "$made" ] && ! printf '%s' "$made" | grep -qE "(^|[^a-z])($PART)([^a-z]|$)"; then echo ask; return; fi
  if has "upgrad|improv|enhanc|polish|refresh|better|nicer|cool|beautiful|pretti|modern|premium|professional|overhaul|revamp|redesign|re-?styl|makeover|glow ?up|level up|next level|stunning|amazing|ugly|boring|bland|generic|dated"; then
    if [ "$part" = 1 ] && [ "$whole" = 0 ]; then echo small; else echo ask; fi
    return
  fi
  echo small
}
# The reply to the question when it comes as an ordinary message. Prints rebuild, improve or nothing.
reply() {
  local c p; c="$(classify "$1")"; p="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
  case "$c" in rebuild|improve) echo "$c"; return ;; esac
  [ "${#p}" -le 240 ] || return 0
  local up=0 re=0
  printf '%s' "$p" | grep -qE 'improv|upgrad|enhanc|polish|keep|^ *(1|a)[.) ]*$|first|option (1|a)' && up=1
  printf '%s' "$p" | grep -qE 'rebuil|scratch|start over|^ *(2|b)[.) ]*$|second|option (2|b)|new (one|design)|replace' && re=1
  [ "$up$re" = 10 ] && echo improve
  [ "$up$re" = 01 ] && echo rebuild
  return 0
}

fonts_in() { grep -rhozE --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist 'import[^;]*next/font/google' "$1" 2>/dev/null | tr '\0' '\n' | grep -oE '\b[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*\b' | sort -u; }
# Every line of the pages and their styles, so an improvement can be told from a replacement.
lines_in() { find "$1" \( -name node_modules -o -name '.?*' -o -name dist -o -name build -o -name out \) -prune -o -type f \( -name '*.tsx' -o -name '*.jsx' -o -name '*.vue' -o -name '*.svelte' -o -name '*.astro' -o -name '*.html' -o -name '*.mdx' -o -name '*.css' \) -size -400k -print0 2>/dev/null | xargs -0 cat 2>/dev/null | head -c 6000000 | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | LC_ALL=C awk 'length($0) > 14' | LC_ALL=C sort -u; }

# What the page says, as runs of three words, and the pictures and films it shows (lines starting with @).
# Class names, styles and markup are left out, so a section can be laid out again and still count as kept.
content_in() {
  find "$1" \( -name node_modules -o -name '.?*' -o -name dist -o -name build -o -name out \) -prune -o -type f \( -name '*.tsx' -o -name '*.jsx' -o -name '*.ts' -o -name '*.js' -o -name '*.vue' -o -name '*.svelte' -o -name '*.astro' -o -name '*.html' -o -name '*.mdx' \) -size -400k -print0 2>/dev/null | xargs -0 cat 2>/dev/null | head -c 4000000 | LC_ALL=C tr '\n\t' '  ' | LC_ALL=C awk '
    function runs(t,   w,n,i) {
      gsub(/&[a-z]+;/," ",t); t=tolower(t); gsub(/[^a-z0-9]+/," ",t); n=split(t,w," ")
      for(i=1;i+2<=n;i++) print w[i],w[i+1],w[i+2]
    }
    function quoted(t,   q,k,i,a,c) {
      while (match(t,/"[^"]*"/)) {
        q=substr(t,RSTART+1,RLENGTH-2); k=substr(t,1,RSTART-1); t=substr(t,RSTART+RLENGTH)
        if (q ~ /\.(jpe?g|png|webp|avif|gif|mp4|webm|svg|glb)$/) { sub(/.*\//,"",q); print "@" q; continue }
        if (k ~ /(class|className|style|d|viewBox|sizes|transform) *= *\{? *$/) continue
        n=split(q,a," "); c=0; for(i=1;i<=n;i++) if (a[i] ~ /[-:\[\/=_]/) c++
        if (n>=3 && c*3<n) runs(q)
      }
    }
    BEGIN { RS="<" }
    { i=index($0,">"); quoted($0); t=i?substr($0,i+1):""; m=split(t,part,/[{}]/)
      for(j=1;j<=m;j++) if (part[j] !~ /[=;]/) runs(part[j]) }' | LC_ALL=C sort -u
}
colours_in() { find "$1" \( -name node_modules -o -name '.?*' -o -name dist -o -name build -o -name out \) -prune -o -type f \( -name '*.css' -o -name '*.scss' -o -name '*.html' -o -name 'tailwind.config.*' \) -size -400k -print0 2>/dev/null | xargs -0 cat 2>/dev/null | tr 'A-Z' 'a-z' | grep -oE '#[0-9a-f]{6}\b|#[0-9a-f]{3}\b|(oklch|hsl|rgb)a?\([^)]*\)' | sort -u; }
pages_in() { (cd "$1" 2>/dev/null && find . \( -name node_modules -o -name '.?*' -o -name dist -o -name build -o -name out \) -prune -o -type f \( -name 'page.tsx' -o -name 'page.jsx' -o -name 'page.js' -o -name 'page.mdx' -o -name '+page.svelte' -o -path '*/pages/*' -o -name '*.html' \) -print | sort); }
# How much of an earlier list is still there, out of 100. A list too short to judge counts as kept.
kept() { # earlier-file now, least
  local all left; all="$(num "$(wc -l < "$1" 2>/dev/null | tr -d ' ')")"
  [ "$all" -ge "$2" ] || { echo 100; return; }
  left="$(num "$(LC_ALL=C comm -12 "$1" - | wc -l | tr -d ' ')")"; echo $((left * 100 / all))
}
# What an improvement lost, in words, or nothing. Its layout may change; what it says and shows may not.
lost() { # cwd
  local b="$dir/$sid.before" said="" n f now
  [ -s "$b" ] && [ -d "$1" ] || return 0
  if [ -e "$b.words" ]; then
    now="$(content_in "$1")"
    n="$(printf '%s\n' "$now" | grep -v '^@' | LC_ALL=C sort -u | kept "$b.words" 20)"; [ "$n" -lt 75 ] && said="$said Only $n% of its words are left."
    n="$(printf '%s\n' "$now" | grep '^@' | LC_ALL=C sort -u | kept "$b.media" 2)"; [ "$n" -lt 60 ] && said="$said Only $n% of its pictures and films are left."
    n="$(colours_in "$1" | LC_ALL=C sort -u | kept "$b.colours" 4)"; [ "$n" -lt 50 ] && said="$said Only $n% of its colours are left."
    now="$(fonts_in "$1")"; for f in $(cat "$b.fonts"); do printf '%s\n' "$now" | grep -qx "$f" || said="$said The typeface $f is gone."; done
    now="$(pages_in "$1")"; while IFS= read -r f; do [ -z "$f" ] || printf '%s\n' "$now" | grep -qxF "$f" || said="$said The page $f is gone."; done < "$b.pages"
  fi
  n="$(lines_in "$1" | kept "$b" 20)"; [ "$n" -lt 30 ] && said="$said Only $n% of its lines are left, so the whole page was written again and not a section or two."
  printf '%s' "$said"
}

# Choose a mode, with what its checks need to compare against later.
start_mode() { # mode cwd
  put mode "$1"
  case "$1" in small|help) put task piece ;; quiet|offer) rm -f "$dir/$sid.task" ;; *) put task page ;; esac
  if [ "$1" = rebuild ]; then : > "$dir/$sid.rebuild"; fonts_in "$2" > "$dir/$sid.fonts"; fi
  if { [ "$1" = ask ] || [ "$1" = improve ] || [ "$1" = help ]; } && [ ! -s "$dir/$sid.before" ]; then
    local b="$dir/$sid.before" all; lines_in "$2" > "$b"
    if [ -d "$2" ]; then
      all="$(content_in "$2")"
      printf '%s\n' "$all" | grep -v '^@' > "$b.words"; printf '%s\n' "$all" | grep '^@' > "$b.media"
      colours_in "$2" | LC_ALL=C sort -u > "$b.colours"; fonts_in "$2" > "$b.fonts"; pages_in "$2" > "$b.pages"
    fi
  fi
  return 0
}

# The answer to the question, read from a line that holds it. Prints rebuild, improve or nothing.
offer_in() { sed -E 's/\\*"label\\*" *: *\\*"[^"]*"//g' | grep -oE '(=|: *)\\*"(Yes, use allui|No, keep it plain|Never in this project)' | tail -1 | grep -oE 'Yes|No|Never' | head -1 | tr 'A-Z' 'a-z'; }
answer_in() { sed -E 's/\\*"label\\*" *: *\\*"[^"]*"//g' | grep -oE '(=|: *)\\*"(Rebuild from scratch|Improve this page)' | tail -1 | grep -oE 'Rebuild|Improve' | tr 'A-Z' 'a-z'; }
# If the answer hook never ran, the transcript still has the answer, or shows which path was taken.
settle() {
  local a
  if [ "$(get mode)" = offer ]; then
    a="$(since | grep '"tool_result"' | grep -E 'Yes, use allui|No, keep it plain|Never in this project' | offer_in)"
    [ -n "$a" ] && agreed "$a" "$1"; return 0
  fi
  [ "$(get mode)" = ask ] || return 0
  a="$(since | grep '"tool_result"' | grep -E 'Rebuild from scratch|Improve this page' | answer_in)"
  # which path was taken only counts once the question was put: starting to rebuild is not an answer
  if [ -z "$a" ] && [ -e "$dir/$sid.asked" ]; then
    if since | grep '"type":"assistant"' | grep -qE '"skill": ?"(allui:)?build-page"|__page_kit"'; then a=rebuild
    elif since | grep '"type":"assistant"' | grep -qE '"skill": ?"(allui:)?upgrade-page"' && since | grep -qE '__get_component"'; then a=improve; fi
  fi
  [ -n "$a" ] && start_mode "$a" "$1"
  return 0
}

# The answer to "want allui to help?"
agreed() { # yes, no or never, cwd
  case "$1" in yes) start_mode help "$2" ;; no) start_mode quiet "$2"; put declined 1 ;; never) remember "$2" off 1; start_mode quiet "$2"; put declined 1 ;; esac
}

# How the reading check is handed in: a command, because what Claude says between two tool calls may be
# kept only as a summary.
handin() { local k=build; [ "$(get mode)" = improve ] && k=improve; printf "bash '%s/scripts/reading-check.sh' %s <<'EOF' (then one line for each check, its word, a colon, and what that part changes about this page, then EOF)" "$root" "$k"; }
# The rules file for this mode, and how many of its reading checks have been written out in a reply.
rules_file() { if [ "$(get mode)" = improve ]; then echo "$guide/upgrade-page.md"; else echo "$guide/use-allui.md"; fi; }
unread() { # prints found, then total, counting only what Claude itself wrote in this request
  local said total=0 found=0 w
  said="$(since | grep '"type":"assistant"' | grep -E '"type":"text"|reading-check\.sh' | sed 's/\\[nt]/ /g' | tr 'A-Z' 'a-z')" # a stored line break is a backslash and an n, which would join on to the word after it
  for w in $(grep -oE '^Reading check [0-9]+ of [0-9]+: [a-z]+' "$(rules_file)" 2>/dev/null | sed 's/.*: //'); do
    total=$((total + 1)); printf '%s' "$said" | grep -qE "(^|[^a-z])$w([^a-z]|\$)" && found=$((found + 1))
  done
  printf '%s\n%s\n' "$found" "$total" # one a line: the finish hook splits on newlines only
}
# A shell command that writes a page's source. Claude often edits this way, and a check that only watches
# the edit tools never sees it: the first real session wrote every file from the shell.
SRC='\.(tsx|jsx|css|scss|html|vue|svelte|astro|mdx)'
SHELL_WRITE=">>? *[^ ;|&<>]*$SRC|tee (-a )?[^;|&]*$SRC|(sed|perl) -[a-z]*i[^;|&]*$SRC|(cp|mv) [^;|&]*$SRC|$SRC.*(write_text|writeFile|\.write\()|(write_text|writeFile|\.write\().*$SRC|git (apply|checkout|restore) "
# The render check's last verdict in the lines given. It is often run after a build in the same command, so
# it can sit anywhere in a result; what follows it tells a real run from a file that only quotes it.
verdict_of() { grep -oE 'ALLUI RENDER CHECK: (PASS|FAIL|UNAVAILABLE)( \(site, [0-9]+ routes\))?\\n +[A-Za-z]' | tail -1 | grep -oE 'PASS|FAIL|UNAVAILABLE' | head -1; }
# True when the pages or their styles are not what they were when the request came in.
touched() { [ -s "$dir/$sid.before" ] && [ -d "$1" ] && ! lines_in "$1" | cmp -s - "$dir/$sid.before"; }

# True when the rules file has been opened again after the given transcript line: its last word came back
# in a result, or it was opened whole (Claude Code answers "unchanged" when the text is still in context).
reread() {
  local f last; f="$(rules_file)"
  [ -s "$f" ] || return 0 # never fetched, so there is nothing to open
  last="$(grep -oE '^Reading check [0-9]+ of [0-9]+: [a-z]+' "$f" | tail -1 | sed 's/.*: //')"
  tail -n "+$(( $1 + 1 ))" "$transcript" 2>/dev/null | grep -v '"type":"assistant"' | grep -qE "Reading check [0-9]+ of [0-9]+: $last" && return 0
  tail -n "+$(( $1 + 1 ))" "$transcript" 2>/dev/null | grep '"type":"assistant"' | grep '"name":"Read"' | grep -F "guide/$(basename "$f")" | grep -qv '"limit"'
}

# The parts of the instructions for kinds of work this request went into, and that were never opened.
unopened() { # names to ask for as well
  local a mine; mine="$(since | grep '"type":"assistant"' | grep -oE 'guide/tells-[a-z]+\.md|tells-[a-z]+\.md' | sort -u)"
  for a in $(cat "$dir/$sid.areas" 2>/dev/null) "$@"; do
    [ -s "$guide/tells-$a.md" ] || continue
    printf '%s' "$mine" | grep -q "tells-$a\.md" || printf ' %s' "$guide/tells-$a.md"
  done
}

. "$root/hooks/scope.sh"
. "$root/hooks/guide.sh"
. "$root/hooks/news.sh"
