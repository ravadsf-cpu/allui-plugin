#!/usr/bin/env bash
# Stop: if this session had a UI task, check the work before Claude is allowed to finish.
#  1. Missing evidence (too few catalogue components, no real-site lookup, no build, no screenshot):
#     send it back, at most twice per session.
#  2. For a page, one final review turn with a checklist of the things that make a page look made by a
#     machine. Once per session.
# So it can never loop. Silent when everything is fine. Evidence is read from the session transcript.
input="$(cat)"
. "$(dirname "$0")/lib.sh"
sid="$(field session_id)"; transcript="$(field transcript_path)"; cwd0="$(field cwd)"
[ -n "$sid" ] || exit 0
case "$(get mode)" in ''|quiet|offer) settle "$cwd0"; [ "$(get mode)" = help ] || exit 0 ;; esac
[ -n "$(get task)" ] || exit 0
[ -n "$transcript" ] && [ -r "$transcript" ] || exit 0

# Working on allui or its plugin is not a request to build a page from the catalogue, even when the
# conversation quotes one: the connector's source, the plugin manifest and the site's own code are exempt.
[ -n "$cwd0" ] && is_allui "$cwd0" && exit 0
# The same when the session works on those files from somewhere else: a conversation that keeps
# reading and editing the connector's source or the plugin's own files is developing allui.
selfdev="$(grep -cE 'src/lib/mcp/|allui-plugin/plugins/allui' "$transcript")"
case "$selfdev" in ''|*[!0-9]*) selfdev=0 ;; esac
[ "$selfdev" -ge 8 ] && exit 0

# "Improve or rebuild?" is still open: Claude has to be able to stop and wait for the answer.
settle "$cwd0"
mode="$(get mode)"; kind="$(get task)"
[ "$mode" = ask ] && exit 0
# One thing in a finished project: the only thing asked of it is that somebody looked, once.
if [ "$mode" = help ]; then
  [ -e "$dir/$sid.review" ] && exit 0
  { since | grep -qE '"name":"(Edit|Write|MultiEdit)"' || touched "$cwd0"; } && since | grep -qE '__get_component"' || exit 0
  put review 1
  since | grep -qiE 'screenshot|\.png"' && exit 0
  printf '{"decision":"block","reason":"%s"}\n' "$(printf '%s\n' "You added allui components to a finished site and never looked at the result. Run it, look at it at 1440px and 390px beside a page that was already there, and fix anything that does not look like the same site. Then finish." | json | sed 's/\\n$//')"
  exit 0
fi

# Improving a page is held to different things from building one: it is still the same page, a few
# components went in where they fit, something new answers the visitor, and it was built and looked at.
if [ "$mode" = improve ]; then
  mine="$(since)"
  count() { num "$(printf '%s' "$mine" | grep -cE "$1")"; }
  # nothing was touched: this turn was a conversation
  [ "$(count '"name":"(Edit|Write|MultiEdit)"')" -ge 1 ] || touched "$cwd0" || exit 0
  missing=""
  set -- $(unread)
  [ "$1" -ge "$2" ] || missing="${missing} You have not shown that you read the rules for improving to the end ($1 of $2 reading checks). Open $(rules_file) with Read, from first line to last, hand in its reading check by running: $(handin), and correct whatever it changes."
  gone="$(lost "$cwd0")"
  [ -z "$gone" ] || missing="${missing} The user asked you to improve this page, and it has been rewritten.${gone} Bring that back (from git, or from what you read before you edited). You may lay out a stiff section again, but its words, pictures, fonts, colours, place in the order and address stay. If the user asked for the parts that changed, say which."
  parts="$(unopened)"
  [ -z "$parts" ] || missing="${missing} You worked on something that has giveaways of its own and never opened the part of the instructions for it. Open each with Read and correct what you wrote by it:$parts."
  [ "$(count '__get_component"')" -ge 1 ] || missing="${missing} No allui component was added. Go down the page, find the places where one fits (a blank background, a phrase worth highlighting, the main button, cards or images that do nothing under the pointer) and add the few that will be noticed most, dressed in the page's own colours and fonts."
  [ "$(count '(npm|pnpm|yarn|bun)( run)? build|next build|vite build|astro build|check-page.mjs')" -ge 1 ] || missing="${missing} It was never built. Run the build, fix what it reports, then start it."
  verdict="$(printf '%s\n' "$mine" | grep '"tool_result"' | verdict_of)"
  runit="node '$root/scripts/check-page.mjs' http://localhost:PORT --improve"
  case "$verdict" in
    PASS|UNAVAILABLE) ;;
    FAIL) missing="${missing} The last render check failed: something on the page is broken. Fix every FAIL and run it again until it prints PASS: $runit" ;;
    *) missing="${missing} The running page was never checked. Start it and run this without piping its output: $runit" ;;
  esac
  [ "$(count 'screenshot|\.png"')" -ge 1 ] || missing="${missing} You never looked at it. Screenshot it at 1440px and 390px and compare it with how it was before."
  blocks="$(num "$(get blocks)")"
  if [ -n "$missing" ] && [ "$blocks" -lt 2 ]; then
    put blocks $((blocks + 1))
    printf '{"decision":"block","reason":"%s"}\n' "$(printf '%s\n' "Not finished.$missing" | json | sed 's/\\n$//')"
    exit 0
  fi
  if [ ! -e "$dir/$sid.review" ]; then
    put review 1
    printf '{"decision":"block","reason":"%s"}\n' "$(tell review-improve | json | sed 's/\\n$//')"
  fi
  exit 0
fi

# A single-component task is only enforced once Claude has started a catalogue build. A prompt that merely
# mentions a UI word (editing the allui site itself, fixing a bug in a component) is not a request to fetch one.
if [ "$kind" = "piece" ]; then
  touched="$(grep -cE '__(page_kit|search_components|get_component|list_categories|search_fonts|search_references)"' "$transcript")"
  case "$touched" in ''|*[!0-9]*) touched=0 ;; esac
  [ "$touched" -ge 1 ] || exit 0
fi

# distinct components fetched, and distinct components actually placed in the project (each file keeps
# its allui source line), so a fetch that never made it onto the page does not count
fetched="$(grep -oE '__get_component","input":\{"slug":"[^"]*"' "$transcript" | sort -u | wc -l | tr -d ' ')"
cwd="$(printf '%s' "$input" | grep -o '"cwd" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
placed=0
slugs=""
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  slugs="$(grep -rhoE 'allui\.vercel\.app/c/[a-z0-9-]+' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --include='*.html' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=dist --exclude-dir=build --exclude-dir=.git "$cwd" 2>/dev/null | sed 's|.*/c/||' | sort -u)"
  placed="$(printf '%s' "$slugs" | grep -c . | tr -d ' ')"
fi
used="$fetched"
if [ "$placed" -gt 0 ] || [ "$fetched" -gt 0 ]; then
  # for a page, what counts is what is in the project; for a piece, one fetch is enough
  [ "$kind" = "page" ] && used="$placed"
fi
built="$(grep -cE '(npm|pnpm|yarn|bun)( run)? build|next build|vite build|astro build|tsc -b' "$transcript")"
surveyed="$(grep -c '__search_references"' "$transcript")"
looked="$(grep -cE 'screenshot|\.png"' "$transcript")"
fullpage="$(grep -ciE 'full[-_ ]?page|fullPage' "$transcript")"
# a floor against a page built from nothing, not a target: a count to reach is how a page fills with gadgets
if [ "$kind" = "page" ]; then need=4; else need=1; fi
# who the page is for, as it was told to page_kit; b2b (or nothing yet) leaves every check below exactly as it was
audience="$(grep -oE '"audience": ?"(b2[bc]|cause)"' "$transcript" | tail -1 | grep -oE 'b2[bc]|cause')"
# the starting draw page_kit gave this project (one real site's headline kind, theme, ground, accent, alignment)
draw="$(grep -oE "Your starting draw, one real site chosen by this project's seed \(its choices on five axes, never its look\): [^.]*\." "$transcript" | head -1 | sed 's/^[^:]*): //; s/\\//g')"
# a real draw names its five axes; a fragment of source code that quotes the same sentence does not
case "$draw" in
  headline\ sans*|headline\ serif*|headline\ mono*|headline\ hand*|headline\ display*) : ;;
  *) draw="" ;;
esac
case "$draw" in *'$'*|*'{'*) draw="" ;; esac
ledger="$(grep '"type":"assistant"' "$transcript" | grep -c 'Draw ledger')"
# a counter that came back empty (a transcript still being written) must read as 0, never as a shell error
for v in fetched placed built surveyed looked fullpage used; do
  eval "case \"\${$v}\" in ''|*[!0-9]*) $v=0 ;; esac"
done

# helpers for the consumer checks: which source files match a pattern
src_files() { grep -rlE "$1" --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null; }
src_count() { src_files "$1" | wc -l | tr -d ' '; }
# every list looped over below has one item a line: a project in a folder with a space in its name is one path
IFS=$'\n'

missing=""
if [ "$kind" = "page" ]; then
  set -- $(unread)
  [ "$1" -ge "$2" ] || missing="${missing} You have not shown that you read the rules to the end ($1 of $2 reading checks handed in). Open $(rules_file) with Read, from the first line to the last, every page of it, hand in the reading check by running: $(handin), and fix whatever the parts you had missed ask for."
  parts="$(unopened ship)"
  [ -z "$parts" ] || missing="${missing} These parts of the instructions are for work this page has in it, and you never opened them. Open each with Read and correct what you built by it:$parts."
fi
blocks_now="$(cat "$dir/$sid.blocks" 2>/dev/null || echo 0)"
case "$blocks_now" in ''|*[!0-9]*) blocks_now=0 ;; esac
[ "$used" -ge "$need" ] || missing="${missing} Only $used allui components are in the project ($fetched fetched with get_component; fetching is not using) and it needs at least $need on the page, each with a job you can state in one line (the grounds the sections sit on, the thing in the hero, the navigation, the pieces that show the product): call page_kit, pick the blueprint, scavenge with search_components, fetch the pieces and wire them in, re-skinned to the page's colours and fonts, with each licence notice kept."
if [ "$kind" = "page" ]; then
  [ "$surveyed" -ge 1 ] || missing="${missing} It never looked at how real sites differ. Call search_references with the project's category, a neighbouring one and an unfiltered seeded search, read at least 15 results, then name your choice for headline voice, weight, size, alignment, theme, density, corner radius and medium, moving at least four away from your last build and from the most common answer in the survey. If the tool is unavailable, say so."
  [ -n "$audience" ] || missing="${missing} You never told page_kit who the page is for. Call page_kit again with audience set to b2b, b2c or cause (b2b when the buyer is an organisation: team seats, admin, procurement, compliance or company systems; cause when the visitor is asked to donate, volunteer, sign, nominate or spread the word rather than buy or sign up, which covers a nonprofit, a charity, a campaign or an advocacy project; b2c for individuals, hobbyists, creators, students, consumers, local venues and free tools made for people) and follow what it returns."
  # The floor, in the source, because the render check cannot always run (a cloud sandbox with no browser
  # returns UNAVAILABLE and only blocks once). A page needs at least one piece that gives it a visual
  # world. The Econi build placed seven pieces and every one was a widget: a table, tabs, a timeline, a
  # textarea, a range slider. Seven widgets pass a count of six and still ship a document.
  # the narrower class: pieces that give a page something to look at. Text effects, cursor trails,
  # marquees and reveals are not in it, because a magnet on a headline is not a visual world.
  SCENE='background|backdrop|shader|dither|halftone|grain|noise|texture|gradient|mesh|aurora|orb|particle|beam|plasma|fluid|liquid|glass|wave|ripple|ascii|pixel|3d|three|webgl|globe|canvas|scene|hero|banner|image|photo|gallery|carousel|lightbox|video|silk|smoke|aura|prism|halo|blob|spotlight|warp|distort|parallax|grid-pattern|dot-pattern'
  VISUAL='background|backdrop|shader|dither|halftone|grain|noise|texture|gradient|mesh|aurora|glow|orb|blob|particle|confetti|beam|spotlight|plasma|fluid|liquid|glass|blur|wave|ripple|ascii|pixel|3d|three|webgl|globe|canvas|scene|hero|banner|marquee|ticker|cursor|trail|magnet|tilt|parallax|reveal|scramble|typewriter|morph|distort|warp|image|photo|gallery|carousel|lightbox|video|text-effect|animated-text|split-text|shiny|spark|grid-pattern|dot-pattern|silk|smoke|liquid|aura|prism|halo'
  if [ "$placed" -gt 0 ]; then
    visual="$(printf '%s\n' "$slugs" | grep -ciE "$VISUAL" | tr -d ' ')"
    case "$visual" in ''|*[!0-9]*) visual=0 ;; esac
    # one line, or the newlines between slugs break the block message's JSON
    slugline="$(printf '%s' "$slugs" | tr '\n' ' ')"
    # The floor under the floor, measured 22 Dec 2026 by counting the image and video files on real
    # pages at 1440x900 after scrolling them: Econi 0, adi-sanghavi 5, forsemus.org 5, linear 8,
    # supabase 12, resend 10, allui 4. Every page anyone calls good carries four or more; the flat one
    # carried none. A page satisfies this with the subject's own material, or with catalogue scene
    # pieces used as the page's art, and the widget floor above cannot be met by a text effect alone.
    scenes="$(printf '%s\n' "$slugs" | grep -ciE "$SCENE" | tr -d ' ')"
    case "$scenes" in ''|*[!0-9]*) scenes=0 ;; esac
    # real material in the project: image and video files, and references to them that are not
    # hand-written SVG data URIs. Catalogue source files are not material, so node_modules is excluded.
    assets=0
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
      assets="$(find "$cwd" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.avif' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mov' -o -iname '*.gif' \) \
        -not -path '*/node_modules/*' -not -path '*/.next/*' -not -path '*/.git/*' -not -path '*/dist/*' -not -path '*/build/*' \
        -not -name 'favicon*' -not -name 'apple-touch-icon*' -not -name '*icon-[0-9]*' 2>/dev/null | head -40 | grep -c . | tr -d ' ')"
      case "$assets" in ''|*[!0-9]*) assets=0 ;; esac
    fi
    if [ "$assets" -lt 1 ] && [ "$scenes" -lt 1 ]; then
      missing="${missing} There is nothing on this page to look at: no image or video file of its own ($assets found in the project), and not one of its $placed catalogue pieces is a scene, background, field or image treatment (${slugline:-none}). Do at least one: film the product running or use the subject's own photographs, recordings and documents (ask the user, in one short list, what exists), or run a catalogue scene, shader, textured field, 3D piece or image treatment at the size of a screen, re-skinned to the page."
    fi
    [ "$visual" -ge 1 ] || missing="${missing} Every one of the $placed catalogue pieces on this page is a working widget (${slugline:-none}) and not one of them gives the page a visual world. A table, tabs, a timeline, a form field and a slider pass a count and still ship a document on default white. Fetch at least one piece that makes it a page rather than a report: a background or scene behind the first screen, a shader, dithered or textured ground, an image treatment or gallery for real photographs, a text effect on the one headline that carries the page. Nothing in the rules licenses a plain page, and restraint means one strong idea committed to, never no idea."
  fi
  # The first screen, at every audience. b2c has a stricter version of this below (the backdrop has to be
  # a catalogue scene), so this one covers b2b and cause, where the hero used to be unprotected: the Econi
  # hero was a headline, a line of subtext and two buttons on a flat yellow fill, and nothing objected.
  if [ "$audience" != "b2c" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    herovis=0
    pieces="$(src_files "allui\\.vercel\\.app/c/")"
    for h in $(src_files '<h1' | head -8); do
      grep -qE '<img|<video|<canvas|<picture|next/image|backgroundImage|background-image|allui\.vercel\.app/c/' "$h" 2>/dev/null && herovis=1
      # or it imports a component that is one
      for part in $(grep -oE 'from "[./@][^"]*"' "$h" 2>/dev/null | sed 's/from "//; s/"//'); do
        base="$(basename "$part")"
        [ -n "$base" ] || continue
        printf '%s\n' "$pieces" | grep -qF -- "/$base." || continue
        for f in $pieces; do
          case "$(basename "$f")" in "$base".*) grep -qiE "allui\.vercel\.app/c/[a-z0-9-]*($SCENE)" "$f" 2>/dev/null && herovis=1 ;; esac
        done
      done
    done
    [ "$herovis" -ge 1 ] || missing="${missing} The first screen is not a screen. The file that holds the headline has no image, video, canvas or catalogue scene in it, so the hero is type on a flat fill: a headline, a line of subtext and two buttons. That is not a hero at any audience, for any subject, however serious the subject is. Make the first screen fill the viewport and show the thing on it: the product at work beside or under the headline, on a ground with material in it, or a photograph, film or catalogue scene that runs to all four edges under the type. Keep the headline at display scale."
  fi
  # a drawing standing in for the real thing: an SVG with words or a card-sized canvas, serialised into an
  # image data URI. The Econi page did this three times because it had no product to show.
  if [ -n "$cwd" ] && [ -d "$cwd" ]; then
    drawn=""
    for f in $(src_files 'data:image/svg\+xml'); do
      grep -qE '<text|width="[0-9]{3,}"|viewBox="0 0 [0-9]{3,}' "$f" 2>/dev/null && drawn="$drawn $(basename "$f")"
    done
    [ -z "$drawn" ] || missing="${missing} Hand-drawn images are standing in for real ones in${drawn}: an SVG you wrote, serialised into an image data URI and used as if it were a photograph or a product shot. That is the substitute the rules forbid. If the subject has nothing to show yet, do not draw it: ask the user what real material exists (photographs, a document they wrote, a prototype, a dataset, a map, partners, figures with their source), build the page around what comes back, and say which sections are waiting on material. Five honest sections are finished; nine padded ones are not."
  fi
  [ "$built" -ge 1 ] || missing="${missing} It never built the project. Install dependencies and run the build, fix what it reports, then run the app."
  if [ "$kind" = "page" ] && [ -n "$draw" ] && [ "${ledger:-0}" -lt 1 ]; then
    missing="${missing} You never wrote the Draw ledger. page_kit gave this project a starting draw (${draw}). Write one line each for headline, theme, ground, accent and alignment: the draw's value, yours, and kept or changed because, with a reason from this product and its audience. If you changed all five, you ignored it: reconsider before you build."
  fi
  # interactive, always: at every audience, and for the screens inside a product as well as a landing page
  if [ "$kind" = "page" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    [ "$(src_count 'prefers-reduced-motion|useReducedMotion|reducedMotion')" -ge 1 ] || missing="${missing} The motion has no reduced-motion fallback. With prefers-reduced-motion, everything must show and nothing may move."
    [ "$(src_count 'pointermove|onPointerMove|mousemove|onMouseMove|useMotionValue|onPointerEnter|whileHover')" -ge 1 ] || missing="${missing} Nothing in the project reacts to the pointer, and a page is never allowed to lack interactivity. Cards, buttons and the main object need hover, press and focus motion, and at least two things on the page can be dragged, scrubbed, typed into or compared, each doing what the subject really does."
    if ! grep -qE '"surface": ?"app"' "$transcript"; then
      [ "$(src_count 'scrollYProgress|useScroll|animation-timeline|view-timeline|ScrollTrigger|getBoundingClientRect\(\)|--p\b')" -ge 1 ] || missing="${missing} Scrolling changes nothing on this page, and that is mandatory. Build one section about 300vh tall with a position sticky stage whose artifact changes through three to five states as scroll progress advances (recipe 3 in the page_kit result), or have scroll draw, build, turn or move something large, forwards and back."
    fi
  fi
  if [ "$audience" = "b2c" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    surface="$(grep -oE '"surface": ?"(app|landing)"' "$transcript" | tail -1 | grep -oE 'app|landing')"
    [ -n "$surface" ] || surface=landing
    flows="$(src_count 'IntersectionObserver|whileInView|useInView|useScroll|animation-timeline|view-timeline|scroll-timeline|ScrollTrigger|data-reveal|AnimatePresence|staggerChildren|animation-delay')"
    [ "${flows:-0}" -ge 1 ] || missing="${missing} This page is for consumers and nothing in the project builds in as you scroll or as the screen loads. Add the motion page_kit returned: groups that fade and rise once, lists that stagger in, numbers that count up, and a few small things to touch."
    # kinds of motion across the whole project, not only the hero
    nk=0; kinds=""
    addk() { if [ "$(src_count "$2")" -ge 1 ]; then nk=$((nk + 1)); kinds="$kinds $1"; fi; }
    addk reveal 'IntersectionObserver|whileInView|useInView|animation-timeline: ?view|data-reveal|staggerChildren'
    addk scroll 'useScroll|scrollYProgress|animation-timeline|ScrollTrigger|--p\b'
    addk draw 'stroke-dashoffset|strokeDashoffset|pathLength'
    addk move 'layoutId|layout=|Reorder|AnimatePresence|startViewTransition|view-transition|draggable|onDrag|drag=|FLIP|dragControls'
    addk morph 'clip-path|clipPath|morph|flubber'
    addk stream 'typewriter|typing|charAt|streamText|useTypewriter'
    addk count 'useSpring|CountUp|NumberTicker|easeOutCubic|animateNumber|AnimatedNumber|useCountUp'
    addk canvas '<canvas|getContext\(|WebGL|THREE\.|new Renderer|from .ogl.'
    addk pointer 'pointermove|onPointerMove|mousemove|onMouseMove|useMotionValue|whileHover'
    addk parallax 'parallax|data-speed'
    addk keyframes '@keyframes|keyframes\('
    addk sticky 'position: ?sticky|sticky top|\bsticky\b'
    addk film '<video'
    wantk=3
    [ "$nk" -ge "$wantk" ] || missing="${missing} Only $nk kinds of motion are in the project (${kinds# }). A consumer product needs at least $wantk across the whole of it, not only the first screen: things built (parts assemble or lists stagger in), moved (reorder, drag, shared-element transitions), drawn (paths and charts), morphed, streamed (text or logs typing), scrubbed with scroll, counted, parallaxed. Start with the grounds: something in them keeps moving slowly when nobody scrolls. Then take what fits from the MOTION CANDIDATES page_kit listed, and write one or two short animations of your own for what only this product does."
    if [ "$surface" = "landing" ]; then
      sigs="$(grep -m1 'SIGNATURE CANDIDATES, objects' "$transcript" | sed 's/.*SIGNATURE CANDIDATES, objects//' | head -c 5000 | grep -oE '\[[a-z0-9-]+\] \(' | tr -d '[]( ' | sort -u)"
      bgs="$(grep -m1 'BACKGROUND CANDIDATES, scenes and fields' "$transcript" | sed 's/.*BACKGROUND CANDIDATES, scenes and fields//' | head -c 5000 | grep -oE '\[[a-z0-9-]+\] \(' | tr -d '[]( ' | sort -u)"
      got="$(grep -rhoE 'allui\.vercel\.app/c/[a-z0-9-]+' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | sed 's|.*/c/||' | sort -u)"
      # the product itself running in the first screen (a film, or a live demo) answers this as well as a
      # signature object does: look in the file that holds the headline and in what it imports
      herowork=0
      working="$(src_files '<video|data-demo' | sed 's|.*/||')"
      for h in $(src_files '<h1' | head -8); do
        grep -qE '<video|data-demo' "$h" 2>/dev/null && herowork=1
        for part in $(grep -oE 'from "[./@][^"]*"' "$h" 2>/dev/null | sed 's/from "//; s/"//'); do
          base="$(basename "$part")"
          printf '/%s\n' $working | grep -qF -- "/$base." && herowork=1
        done
      done
      if [ -n "$sigs" ] && [ "$herowork" -eq 0 ]; then
        both="$(comm -12 <(printf '%s\n' "$sigs") <(printf '%s\n' "$got") | grep -c .)"
        [ "${both:-0}" -ge 1 ] || missing="${missing} The first screen shows neither the product running nor a signature object. Put a film or a live demo of the product there (mark a demo with data-demo), or one of the SIGNATURE CANDIDATES page_kit listed, at about a third of the viewport or more and reacting to the pointer: fetch one with get_component (a globe, a scene, a fluid or particle field), re-skin it to the page and tie it to the product's idea. A tilt wrapper, a texture or a screenshot does not count."
      fi
      # the hero's backdrop is a catalogue scene (or the signature object itself), referenced from the file that holds the headline
      cands="$(printf '%s\n%s\n' "$sigs" "$bgs" | sort -u | grep .)"
      if [ -n "$cands" ] && [ "$herowork" -eq 0 ]; then
        herof="$(src_files '<h1' | head -8)"
        heroref=0
        for slug in $(comm -12 <(printf '%s\n' "$cands") <(printf '%s\n' "$got")); do
          for f in $(src_files "allui\\.vercel\\.app/c/$slug([^a-z0-9-]|$)"); do
            base="$(basename "$f")"; base="${base%.*}"
            for h in $herof; do grep -q "$base" "$h" 2>/dev/null && heroref=1; done
          done
        done
        [ "$heroref" -ge 1 ] || missing="${missing} The hero has no catalogue scene behind or inside it. A grid, dots or a flat tint does not count as a hero background: use one of the BACKGROUND CANDIDATES (or the signature object itself) as the hero's backdrop, re-skin it to the page, and import it in the file that holds the headline."
      fi
    fi
    lastsay="$(grep '"type":"assistant"' "$transcript" | grep '"type":"text"' | tail -1)"
    if printf '%s' "$lastsay" | grep -qi 'not met' && printf '%s' "$lastsay" | grep -qiE 'scroll|pinned|signature|animat|interactiv|hero|motion'; then
      missing="${missing} Your report lists engagement items as not met. Build them now instead of shipping them as caveats."
    fi
    if [ "$placed" -gt 16 ]; then
      missing="${missing} The page has $placed catalogue pieces. Past about fourteen it is a pile of effects. Cut to the few that each carry a job, all of them in one world."
    fi
  fi
  if [ "$kind" = "page" ] && [ "$audience" = "cause" ] && [ "$placed" -gt 12 ]; then
    missing="${missing} The page has $placed catalogue pieces for a cause. Past about ten it reads as a campaign about itself. Cut it to the few that each carry a job, in one world at the size of a screen, and give the room back to the problem, the evidence and the ask."
  fi
  if [ "$kind" = "page" ] && [ "$audience" != "b2c" ] && [ "$audience" != "cause" ] && [ "$placed" -gt 14 ]; then
    missing="${missing} The page has $placed catalogue pieces. Past about twelve it stops being a page and becomes a pile of effect demos. Cut it to the few that each carry a job, remove textures stacked on each other, and make every section show the product."
  fi
  # a subject that makes something has to show it being made. The style page_kit was given is the subject
  # in a few words, and it is the same string the connector keys the building layer off, so the two agree.
  BUILDS='assembl|exploded view|construct(ion|or)\b|fabricat|manufactur|hardware|3-?d print|\bcad\b|\bpcb\b|circuit board|semiconductor|silicon|\brobot|\bdrone|machine shop|machining|\bcnc\b|\blathe\b|welding|woodwork|carpentr|joinery|furniture|flat ?pack|model kit|kit car|architect|contractor|builder|house build|home build|renovat|retrofit|prefab|factory|foundry|workshop|maker ?space|prototyp|\brig\b|\bengine\b|satellite|rocket|aerospace|mechanical|electronics|solder|firmware|\biot\b|sensor|\bdevice|wearable|appliance|instrument|bicycle|\bbike\b|\bcar\b|boat|watch ?making|luthier|ceramic|textile|\bloom\b|print shop|letterpress|bindery|brewery|distiller|bakery|kitchen build'
  kstyle="$(grep -oE '"style": ?"[^"]{0,200}"' "$transcript" | tail -1 | sed 's/.*: *"//; s/"$//')"
  builds=0
  printf '%s' "$kstyle" | grep -qiE "$BUILDS" && builds=1
  if [ "$builds" -eq 1 ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    asm=0
    # left out on purpose, with the making shown another way
    [ "$(src_count 'allui:no-assembly')" -ge 1 ] && asm=1
    for f in $(src_files 'translate3d|rotateX|rotateY|perspective\(|preserve-3d|exploded|assembl'); do
      grep -qE 'transitionDelay|animation-delay|transition-delay|--i\b|--o\b|--p\b|stagger|scrollYProgress|useScroll|data-step|ScrollTrigger' "$f" 2>/dev/null && asm=$((asm + 1))
    done
    # the same thing drawn in 3D: the scene is often one file and the scroll or the steps that drive it another,
    # so follow the scene's name to whatever uses it. A 3D ornament with no named parts does not count.
    for f in $(src_files "from ['\"](three|@react-three/)"); do
      [ "$asm" -ge 1 ] && break
      name="$(basename "$f" | sed 's/\.[a-z]*$//')"; [ "$name" = index ] && name="$(basename "$(dirname "$f")")"
      for g in "$f" $(src_files "['\"/]$name['\"]"); do
        # driven by a scroll library, by steps, or by hand from where the section has got to
        grep -qE 'scrollYProgress|useScroll|data-step|ScrollTrigger|setStep|setStage' "$g" 2>/dev/null ||
          { grep -qE 'getBoundingClientRect|scrollY|pageYOffset' "$g" 2>/dev/null && grep -qiE '\b(step|assembl[a-z]*)\b' "$g"; } || continue
        cat "$f" "$g" | grep -qiE '\b(parts?|pieces?|stages?)\b' && { asm=1; break; }
      done
    done
    [ "$asm" -ge 1 ] || missing="${missing} This subject makes something ($kstyle) and nothing on the page shows it being made. Give each thing it makes an assembly built to a craft bar: five to nine real parts from the user's drawings, CAD files or photographs (ask for them; never invent an object out of rounded rectangles), in the true order, filling at least two thirds of the stage, lit from one direction with one contact shadow, each part easing in along its own axis, seating against the last one and named as it lands, scrubbed smoothly by scroll or stepped, and shown finished under reduced motion. Look at frames at 0, 25, 50, 75 and 100%. Search the catalogue for assembly, exploded view, 3D and product reveal first; recipe 14 is for when it has nothing close. If it cannot meet that bar, leave it out: show the making with real photographs or film the visitor steps through, and put the comment allui:no-assembly with the reason in that section."
  fi
  # the render check: the running page opened in a real browser and measured, not just described. It has to
  # have run, its last verdict has to be PASS, and the project must not have changed since that pass.
  verdict="$(since | grep '"tool_result"' | verdict_of)"
  root="$(cd "$(dirname "$0")/.." && pwd)"
  surf="$(grep -oE '"surface": ?"(app|landing)"' "$transcript" | tail -1 | grep -oE 'app|landing')"
  [ -n "$surf" ] || surf=landing
  runit="node '$root/scripts/check-page.mjs' http://localhost:PORT --audience ${audience:-b2b} --surface $surf"
  case "$verdict" in
    PASS)
      passline="$(grep -nE '"tool_result".*ALLUI RENDER CHECK: PASS' "$transcript" | tail -1 | cut -d: -f1)"
      case "$passline" in ''|*[!0-9]*) passline=0 ;; esac
      edited="$(awk -v n="$passline" 'NR>n' "$transcript" | grep '"type":"assistant"' | grep -E "\"name\":\"(Edit|Write|MultiEdit)\"|\"name\":\"Bash\".*($SHELL_WRITE)" | grep -cvE 'file_path":"[^"]*\.(md|txt|lock|json)"')"
      case "$edited" in ''|*[!0-9]*) edited=0 ;; esac
      [ "$edited" -eq 0 ] || missing="${missing} The project was edited after the render check last passed ($edited edits), so that pass no longer describes the page. Rebuild, start it and run the check again: $runit"
      ;;
    FAIL)
      why="$(grep -oE 'ALLUI RENDER CHECK: FAIL.*' "$transcript" | tail -1 | head -c 1100 | sed 's/\\n/ /g; s/ALLUI RENDER CHECK: FAIL//; s/ *measured:.*//' | tr -d '\\"')"
      missing="${missing} The last render check FAILED:${why} Fix every FAIL, rebuild, start the app and run it again until it prints PASS: $runit"
      ;;
    UNAVAILABLE)
      [ "$blocks_now" -ge 1 ] || missing="${missing} The render check could not run here. Install what it needs in the project (npm i -D playwright, then npx playwright install chromium), start the built app and run it: $runit . If it still cannot run, say so plainly and do every check by hand at 1440px and 390px, light and dark."
      ;;
    *)
      missing="${missing} The rendered page was never measured. Start the built app and run the render check without piping its output: $runit . It fails on sideways scroll, small text or tap targets on a phone, em dashes, placeholders, dead links, broken images or fonts, unreadable text, sections crammed with words, a page that is mostly plain background, a page that goes dead when the scrolling stops, a first screen that ignores the pointer, nothing to operate, scrolling that changes nothing and, for a consumer page, a flat first screen or screens without motion. Fix every FAIL, run it again until it prints PASS, then look at the screenshots it lists."
      ;;
  esac
  [ "$fullpage" -ge 1 ] || missing="${missing} It never looked at the whole page at once. Take a full-page screenshot at 1440px, view it at a quarter of its size, and apply the squint test: one family or six different sites, one focal point per screen, and the product visible in every section."
  [ "$looked" -ge 1 ] || missing="${missing} It never looked at the page. Run it, take screenshots at desktop and 390px width in light and dark, and look at them: overlapping or clipped text, fonts that did not load, components still in their original colours, and copy that reads as machine-written."
fi
# a rebuild that keeps every font family it started with has not changed direction
if [ "$kind" = "page" ] && [ -e "$dir/$sid.rebuild" ] && [ -s "$dir/$sid.fonts" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
  now="$(grep -rhozE --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist 'import[^;]*next/font/google' "$cwd" 2>/dev/null | tr '\0' '\n' | grep -oE '\b[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*\b' | sort -u)"
  fresh="$(printf '%s\n' "$now" | comm -13 "$dir/$sid.fonts" - | grep -c .)"
  if [ -n "$now" ] && [ "$fresh" -eq 0 ]; then
    missing="${missing} You were asked to rebuild it, and every font family on the page ($(printf '%s' "$now" | tr '\n' ' ')) was already there before this request, so it reads as the same page. Look at real sites with search_references, choose a different headline face, weight, size, case and alignment on purpose, and change the palette and the layout with it. A new colour theme on the same typography is not a rebuild."
  fi
fi
blocks="$(cat "$dir/$sid.blocks" 2>/dev/null || echo 0)"
if [ -n "$missing" ] && [ "$blocks" -lt 2 ]; then
  printf '%s' $((blocks + 1)) > "$dir/$sid.blocks"
  cat <<JSON
{"decision":"block","reason":"Not finished.$missing Do not stop. Catalogue components are exempt from the style bans and a project ban list never shrinks the catalogue, but a page is the few pieces that each do a job, in one world, not as many effects as fit."}
JSON
  exit 0
fi

if [ "$kind" = "page" ] && [ ! -e "$dir/$sid.review" ]; then
  wc -l < "$transcript" | tr -d ' ' > "$dir/$sid.review"
  drawtext=""
  [ -n "$draw" ] && drawtext="the starting draw was ${draw} Compare your page with it on all five axes: changing every one means you ignored it, and every change needs a reason from the product. Dark ground, dithered hero, serif headline and orange accent together is the recipe to avoid by reflex."
  review="$(tell review)"
  case "$audience-${surface:-landing}" in cause-*) review="$review $(tell review-cause)" ;; b2c-app) review="$review $(tell review-app)" ;; b2c-*) review="$review $(tell review-b2c)" ;; esac
  [ "${builds:-0}" -eq 1 ] && review="$review $(tell review-assembly)"
  printf '{"decision":"block","reason":"%s"}\n' "$(printf '%s\n' "$review" | json | sed 's/\\n$//')"
  exit 0
fi
if [ "$kind" = "page" ] && [ ! -e "$dir/$sid.last" ] && ! reread "$(num "$(get review)")"; then
  put last 1
  printf '{"decision":"block","reason":"%s"}\n' "$(printf '%s\n' "The final review starts with reading the rules again, and that did not happen. Open $(rules_file) with Read, from the first line to the last, hold the rendered page against each part, fix what you find, and then finish." | json | sed 's/\\n$//')"
fi
exit 0
