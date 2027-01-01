#!/usr/bin/env bash
# PostToolUse (Write|Edit|Bash): scan the file Claude just wrote for the commonly used AI-default tells and
# tell Claude at once. This breaks the autopilot at the moment it happens. Catalogue component files
# (which carry an allui source line) are left alone: their art is curated. Silent when clean.
# Claude often writes files from the shell, so after a command the files that changed are scanned the same way.
# Every file is checked, always. What happens next depends on what the user agreed to: during a build, an
# improvement or something allui was asked to help with, Claude is told, about its own lines only. Otherwise
# it is written down and left alone, and mentioned the next time there is a question to ask.
input="$(cat)"
. "$(dirname "$0")/lib.sh"
sid="$(field session_id)"; cwd="$(field cwd)"; mode="$(get mode)"
say_it() { # what is wrong, where to read, and how the files are called
  local out="$1" near="$2" msg said=""
  msg="The user's allui plugin rules list the following as things they do not want in code Claude writes itself (catalogue components are exempt, and this is not one). $3 contains:"$'\n'"$out"$'\n'"Replace each with something specific to this page: fold an eyebrow label into the headline or drop it, remove any glow or shadow behind letters, use a catalogue background or text effect instead of writing your own glow, bloom, aurora, gradient or blob, use the user's real content instead of invented stats and logos, and name actions and outcomes instead of generic button copy. Choose a distinctive font pairing, keep headline weights light to medium, and write the words as one specific claim from the project instead of fragments or stock phrases."
  [ -z "$out" ] || said="$(printf '"decision":"block","reason":"%s"' "$(printf '%s' "$msg" | json | sed 's/\\n$//')")"
  [ -z "$near" ] || said="$said${said:+,}$(printf '"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"%s"}' "$(printf '%s' "$near" | json | sed 's/\\n$//')")"
  printf '{%s}\n' "$said"
}
if [ "$(field tool_name)" = Bash ]; then
  [ -n "$sid" ] && [ -d "$cwd" ] && [ "$cwd" != / ] && [ "$cwd" != "$HOME" ] || exit 0
  ran="$(field command)"; stamp="$dir/$sid.scanned"; last="$stamp"; [ -e "$last" ] || last="$dir/$sid.mode"
  # with nothing under way, only a command that plainly writes a page is worth a look through the project
  case "$mode" in new|rebuild|improve|help|small) ;; *) printf '%s' "$ran" | grep -qE "$SHELL_WRITE" || exit 0 ;; esac
  # a starter, a registry or git put these files there, not Claude
  if [ ! -e "$last" ] || printf '%s' "$ran" | grep -qE 'create-[a-z]+|npm (init|create)|shadcn|degit|git (checkout|restore|stash|clone|pull|merge|switch|reset)'; then mkdir -p "$dir"; : > "$stamp"; exit 0; fi
  changed="$(find "$cwd" \( -name node_modules -o -name '.?*' -o -name dist -o -name build -o -name out -o -name coverage -o -name vendor \) -prune -o -type f \( -name '*.tsx' -o -name '*.jsx' -o -name '*.ts' -o -name '*.js' -o -name '*.css' -o -name '*.scss' -o -name '*.html' -o -name '*.vue' -o -name '*.svelte' -o -name '*.astro' -o -name '*.mdx' \) ! -name '*.d.ts' -size -400k -newer "$last" -print 2>/dev/null | head -20)"
  : > "$stamp"
  [ -n "$changed" ] || exit 0
  to="$(mktemp -d)" || exit 0
  # five at a time, each to a file of its own, so that twenty files are done well inside the hook's time
  n=10
  while IFS= read -r f; do
    n=$((n + 1)); printf '{"session_id":"%s","cwd":"%s","tool_input":{"file_path":"%s"}}' "$sid" "$cwd" "$f" | ALLUI_SCAN_TO="$to/$n" "$0" &
    [ $((n % 5)) = 0 ] && wait
  done <<< "$changed"
  wait
  # a command can write many files: what is said about them stays under the size Claude Code cuts at
  out="$(cat "$to"/*.out 2>/dev/null | head -c 6500)"; near="$(cat "$to"/*.near 2>/dev/null | awk '{ k = $0; sub(/^.* in it\. /, "", k) } !had[k]++')"; rm -rf "$to"
  [ -z "$out$near" ] || say_it "$out" "$near" "What you just wrote from the shell"
  exit 0
fi
file="$(printf '%s' "$input" | grep -o '"file_path" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
[ -n "$file" ] && [ -r "$file" ] || exit 0
case "$file" in *node_modules*|*/.next/*|*/dist/*|*/build/*) exit 0 ;; esac
case "$file" in *.tsx|*.jsx|*.ts|*.js|*.css|*.scss|*.html|*.vue|*.svelte|*.astro|*.mdx) ;; *) exit 0 ;; esac
grep -q 'allui\.vercel\.app/c/' "$file" && exit 0
# catalogue components always open with their licence notice; they are exempt even without the allui line
head -8 "$file" | grep -qiE 'copyright|licen[cs]e' && exit 0
# allui's own source is exempt, the way the Stop hook already exempts it: the connector's guidance and the
# plugin's hooks have to name the banned things in order to ban them, and every edit to them tripped the scan.
case "$file" in */src/lib/mcp/*|*/allui-plugin/plugins/*|*/plugins/allui/*|*/plugins/allui-lite/*) exit 0 ;; esac

out=""
# lines that were there before this request are the user's, not Claude's
before="$dir/$sid.before"; case "$mode" in improve|help|small) [ -s "$before" ] || before="" ;; *) before="" ;; esac
own() { if [ -n "$before" ]; then awk -v f="$before" 'BEGIN{while((getline l < f)>0) had[l]=1} {t=$0; sub(/^[0-9]+:/,"",t); gsub(/^[ \t]+|[ \t]+$/,"",t); if(!(t in had)) print}'; else cat; fi; }
check() { # label, regex, lines let through
  local hits
  hits="$(grep -n -E -- "$2" "$file" 2>/dev/null | own | awk -F: -v ok=" ${3:-} " 'index(ok, " " $1 " ") == 0' | head -4 | cut -c1-110)"
  if [ -n "$hits" ]; then out="${out}${1}:"$'\n'"${hits}"$'\n'; fi
}
check "ALL-CAPS TRACKED LABEL (eyebrow above a title)" 'uppercase.*tracking-|tracking-.*uppercase|text-transform: *uppercase.*letter-spacing|letter-spacing.*text-transform: *uppercase'
# eyebrow written as a style object or CSS block, where the two properties sit on different lines
if grep -qE 'textTransform: *["'"'"']uppercase|text-transform: *uppercase' "$file" && grep -qE 'letterSpacing|letter-spacing' "$file"; then
  hits="$(grep -n -E 'textTransform: *["'"'"']uppercase|text-transform: *uppercase' "$file" | own | head -3 | cut -c1-110)"
  [ -z "$hits" ] || out="${out}ALL-CAPS TRACKED LABEL (eyebrow above a title, written as a style):"$'\n'"${hits}"$'\n'
fi
check "GLOW OR SHADOW BEHIND LETTERS" 'text-shadow|textShadow|\[text-shadow|drop-shadow.*(text-|font-)|(text-|font-).*drop-shadow|filter: *drop-shadow.*(h1|h2|h3)'
check "GRADIENT-FILLED TEXT" 'bg-clip-text|background-clip: *text|-webkit-background-clip: *text'
check "GLOW, BLOOM OR AURORA WRITTEN BY YOU" 'aurora|bloom|[^a-zA-Z]glow[^a-zA-Z]|-glow|glow-'
check "BLURRED GRADIENT BLOB OR LIGHT ORB" 'blur-(2xl|3xl)|blur-\[[0-9]{2,3}px\]|blur\([0-9]{2,3}px\).*(background|gradient|bg-)|(background|gradient|bg-).*blur\([0-9]{2,3}px\)'
# One exception: a slight fade that joins two sections, marked allui:allow-fade on its line or the line above.
# Straight up or down only, and two in a file at most, so the mark cannot let a gradient wash back in.
joins="$(awk '/allui:allow-fade/ {m=NR} m && NR-m<=2 && /linear-gradient\(|bg-(gradient|linear)-to-[tb][^a-z]/ && !/radial|conic|to (right|left)|[^0-9](45|90|135|225|270|315)deg/ {print NR; m=0; if (++n==2) exit}' "$file")"
check "GRADIENT BACKGROUND WRITTEN BY YOU (use a catalogue background piece or a flat colour)" 'bg-gradient-to-|bg-linear-to-|bg-radial|bg-conic|linear-gradient\(|radial-gradient\(|conic-gradient\(' "$(echo $joins)"
check "GLOWING SHADOW" 'shadow-\[0_0_[0-9]|box-shadow: *0 0 [0-9]|boxShadow: *"0 0 '
check "PULSING OR PINGING DOT" 'animate-pulse|animate-ping'
check "SPARKLES ICON" 'Sparkles?[^a-z]'
check "TRUSTED-BY STRIP" '[Tt]rusted by|[Ll]oved by|[Uu]sed by teams'
check "BUZZWORD OR GENERIC BUTTON COPY" 'Get [Ss]tarted|Learn [Mm]ore|Seamless|Effortless|Supercharge|Unlock the|Elevate your|Revolutioniz|Empower|Cutting-edge|Next-gen|[0-9]{1,3},000\+|99\.9%'
check "EM DASH" '—'
# type: the "everything bold, one default font, crushed tracking" look. A file may opt out with a comment
# when the face was drawn to be heavy (allui:allow-heavy) or the user asked for a font by name (allui:allow-font).
grep -q 'allui:allow-heavy' "$file" || check "HEADING OR TEXT WEIGHT 800 OR 900 (use 300 to 600 for headlines)" 'font-(extrabold|black)|font-\[(800|900)\]|font-weight: *(800|900)|fontWeight: *["'"'"']?(800|900)'
check "HEADING LINE-HEIGHT BELOW 1.05 (descenders touch the next line; use 1.08 to 1.2)" 'leading-none|leading-\[0?\.[0-9]+\]|line-height: *0?\.[0-9]+|lineHeight: *0?\.[0-9]+'
check "DISPLAY TRACKING TIGHTER THAN -0.04em (letters collide)" 'tracking-tighter|letter-spacing: *-0\.(0[4-9]|[1-9])|letterSpacing: *["'"'"']?-0\.(0[4-9]|[1-9])|tracking-\[-0\.(0[4-9]|[1-9])'
grep -q 'allui:allow-font' "$file" || check "DEFAULT FONT (choose a distinctive family: a newspaper serif, a script accent, a quirky grotesk)" '(font-family|fontFamily|googleapis|@fontsource|--font)[^;]*\b(Inter|Geist|Space.Grotesk|DM.Sans|Poppins|Montserrat|Plus.Jakarta|Instrument.Serif|Playfair.Display|Outfit|Manrope|Roboto|Open.Sans)\b|import *\{[^}]*\b(Inter|Geist|Space_Grotesk|DM_Sans|Poppins|Montserrat|Plus_Jakarta_Sans|Instrument_Serif|Playfair_Display|Outfit|Manrope|Roboto|Open_Sans)\b[^}]*\} *from *["'"'"']next/font'
# words: the phrases that read as machine-written
hits="$(grep -n -i -E "not just |more than just|isn't just|it's not [^.]{0,40}, it's|whether you're|in today's|say goodbye|to the next level|all-in-one|your go-to|everything you need to|built for [a-z]+ who|designed to help" "$file" 2>/dev/null | own | head -4 | cut -c1-110)"
if [ -n "$hits" ]; then out="${out}AI-SOUNDING COPY (write one specific claim from the project's facts):"$'\n'"${hits}"$'\n'; fi
hits="$(grep -n -E '[A-Z][a-z]+( [A-Za-z]+){0,2}\. [A-Z][a-z]+( [A-Za-z]+){0,2}\. [A-Z][a-z]+( [A-Za-z]+){0,2}\.' "$file" 2>/dev/null | grep -v -E '^[0-9]+: *(//|\*|/\*)' | own | head -4 | cut -c1-110)"
if [ -n "$hits" ]; then out="${out}THREE SHORT FRAGMENTS IN A ROW (rewrite as one real sentence):"$'\n'"${hits}"$'\n'; fi
check "PURPLE OR INDIGO DEFAULT" 'from-(purple|indigo|violet)-|to-(purple|indigo|violet)-|bg-(indigo|violet|purple)-[0-9]+'
check "PLACEHOLDER LEAKAGE" 'Lorem ipsum|Your Company|href="#"|@example\.com|(John|Jane) (Doe|Smith)|[^a-zA-Z]Acme[^a-z]|pravatar\.cc|placehold\.co|via\.placeholder|picsum\.photos|randomuser\.me|ui-avatars\.com'
check "PHOTOGRAPH LOADED FROM A STOCK SITE (download it, size it, keep the credit)" 'images\.unsplash\.com|images\.pexels\.com|cdn\.pixabay\.com'
check "MORE WORDS THAT FIT ANY PRODUCT" '[Uu]nleash|[Gg]ame[- ]chang|[Ww]orld-class|[Bb]est-in-class|[Ss]tate-of-the-art|[Ss]treamline your|[Tt]ransform your|[Hh]arness the|[Ee]mbark on'
check "ERROR OR EMPTY WORDS THAT SAY NOTHING (say what happened and what to do next)" '[>"'"'"'`](Oops|Whoops|Uh[- ]oh)|Something went wrong|An (unexpected |unknown )?error (has )?occurred|Nothing to see here'
check "TRANSITION ON EVERYTHING (name the properties that change)" '(^|[^a-z-])transition-all([^a-z]|$)|transition: *all|transition: *["'"'"']all '
check "ZOOM BLOCKED ON PHONES" 'userScalable: *false|maximumScale: *1[^0-9.]|user-scalable=(no|0)|maximum-scale=1[^0-9.]'
check "FULL HEIGHT IN vh (a phone hides the bottom behind its own bar; use svh or dvh)" '(^|[^a-z-])h-screen([^a-z]|$)|(^|[^a-z-])height: *["'"'"']?100vh'
check "GROUND FIXED BY background-attachment (iPhones do not hold it)" '(^|[^a-z-])bg-fixed([^a-z]|$)|background-attachment: *fixed|backgroundAttachment: *["'"'"']fixed'
check "WHOLE ICON SET IMPORTED" 'import +\* +as +[A-Za-z]+ +from +["'"'"'](lucide-react|react-icons[^"'"'"']*|@heroicons[^"'"'"']*|@tabler/icons-react)'
check "KEY THAT CHANGES ON EVERY RENDER" 'key=\{ *(Math\.random|crypto\.randomUUID|Date\.now)'
check "SECRET IN THE SOURCE (take it out, keep it in the server's environment, and tell the user to replace it)" 'sk_(live|test)_[A-Za-z0-9]{10}|rk_live_[A-Za-z0-9]{10}|sk-(ant|proj)-[A-Za-z0-9_-]{10}|sb_secret_[A-Za-z0-9_]{8}|AKIA[0-9A-Z]{16}|gh[po]_[A-Za-z0-9]{30}|xox[bp]-[0-9]{6}|-----BEGIN [A-Z ]*PRIVATE KEY'
check "SECRET SENT TO THE BROWSER (a public prefix puts it in the page)" '(NEXT_PUBLIC|VITE|REACT_APP|PUBLIC|EXPO_PUBLIC)_[A-Z_]*(SECRET|SERVICE_ROLE|PRIVATE_KEY|PASSWORD)'
# a thing that can be clicked and is not a button: no keyboard, no focus. A backdrop that only closes is let through.
hits="$(grep -n -E '<(div|span|li|p|img)( [^>]*)? (onClick|@click|on:click|onclick)=' "$file" 2>/dev/null | grep -vE 'role=|aria-hidden|stopPropagation|[Oo]verlay|[Bb]ackdrop' | own | head -4 | cut -c1-110)"
if [ -n "$hits" ]; then out="${out}CLICKABLE ELEMENT THE KEYBOARD CANNOT REACH (use a button or a link):"$'\n'"${hits}"$'\n'; fi
# the focus ring taken away, with nothing in the file put in its place
if ! grep -qE 'focus-visible|focus:(ring|border|outline|bg|shadow|underline)|focus-within|:focus[^-a-z]' "$file"; then
  check "FOCUS RING REMOVED (give a focus-visible one instead)" '(^|[^a-z-])outline-(none|hidden)([^a-z]|$)|outline: *(none|0)[^.0-9]|outline: *["'"'"']none'
fi
case "$mode" in
  new|rebuild|improve|help|small) ;;
  *) # nobody asked allui to act here
    [ -n "$sid" ] && ! is_off "$cwd" || exit 0
    mkdir -p "$dir"; touch "$dir/$sid.noticed"
    { awk -F'\t' -v f="$file" '$1 != f' "$dir/$sid.noticed"; [ -z "$out" ] || printf '%s\t%s\n' "$file" "$(printf '%s\n' "$out" | grep -E '^[A-Z][A-Z0-9 ,.-]{5,}.*:$' | sed -E 's/ ?\(.*//; s/:$//' | tr 'A-Z' 'a-z' | sort -u | paste -sd';' -)"; } > "$dir/$sid.noticed.new"
    mv "$dir/$sid.noticed.new" "$dir/$sid.noticed"; exit 0 ;;
esac
# Work that has giveaways of its own, behind the page: point at the part of the instructions for it, once.
# An improvement is pointed at it only for lines of its own, so a form it never touched is left alone.
area() { # name, what it is, regex, file paths that are enough by themselves
  local f="$guide/tells-$1.md"
  [ -s "$f" ] && ! grep -qx "$1" "$dir/$sid.areas" 2>/dev/null || return 0
  printf '%s' "$file" | grep -qE -- "${4:-^$}" || [ -n "$(grep -n -E -- "$3" "$file" 2>/dev/null | own | head -1)" ] || return 0
  mkdir -p "$dir"; printf '%s\n' "$1" >> "$dir/$sid.areas"
  near="${near}$file has $2 in it. Before you write more of it, open $f with Read: what gives such work away, and what breaks it. Then correct what you wrote by it."$'\n'
}
near=""
area forms "a form or a sign-in" '<form|type="(email|password|tel)"|useForm\(|signIn(With)?[A-Z(]|signUp\(' '/(login|log-in|sign-?in|sign-?up|register|onboarding|checkout|settings|account)[/.]'
area app "a screen of an application" 'DataTable|<Sidebar|useReactTable|<(Line|Bar|Area)Chart|role="grid"' '/(dashboard|admin|settings|billing)[/.]|\(app\)/'
area pricing "prices or a payment" '/ ?mo(nth)?\b|per month|[Bb]illed (monthly|yearly|annually)|checkout\.sessions|@stripe/|loadStripe|PricingTable' '/(pricing|plans|checkout|billing)[/.]'
area server "code that runs on the server" '^ *["'"'"']use server["'"'"']|NextResponse|new Hono\(|express\(\)|[Ff]astify\(|createServerClient|service_role|export (async function|const) (POST|PUT|PATCH|DELETE)' '/api/.*\.(ts|js)$|/route\.(ts|js)$|/(server|supabase/functions)/'
area email "an email" '@react-email|from ["'"'"'](resend|nodemailer|postmark)["'"'"']|@sendgrid|resend\.emails' '/emails?/'
area ai "a model behind it" '@anthropic-ai/|from ["'"'"'](openai|ai|@ai-sdk/[a-z-]+|@google/genai)["'"'"']|streamText\(|useChat\(|messages\.create\('
[ -n "$out$near" ] || exit 0

if [ -n "$ALLUI_SCAN_TO" ]; then
  [ -z "$out" ] || printf 'In %s:\n%s' "$file" "$out" >> "$ALLUI_SCAN_TO.out"
  [ -z "$near" ] || printf '%s' "$near" >> "$ALLUI_SCAN_TO.near"; exit 0
fi
say_it "$out" "$near" "The file you just wrote, $file,"
exit 0
