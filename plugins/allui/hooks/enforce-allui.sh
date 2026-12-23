#!/usr/bin/env bash
# Stop: if this session had a UI task, check the work before Claude is allowed to finish.
#  1. Missing evidence (too few catalogue components, no real-site lookup, no build, no screenshot):
#     send it back, at most twice per session.
#  2. For a page, one final review turn with a checklist of the things that make a page look made by a
#     machine. Once per session.
# So it can never loop. Silent when everything is fine. Evidence is read from the session transcript.
input="$(cat)"
sid="$(printf '%s' "$input" | grep -o '"session_id" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
transcript="$(printf '%s' "$input" | grep -o '"transcript_path" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
[ -n "$sid" ] || exit 0
dir="${TMPDIR:-/tmp}/allui-guard"
kind="$(cat "$dir/$sid.task" 2>/dev/null)"
[ -n "$kind" ] || exit 0
[ -n "$transcript" ] && [ -r "$transcript" ] || exit 0

# Working on allui or its plugin is not a request to build a page from the catalogue, even when the
# conversation quotes one: the connector's source, the plugin manifest and the site's own code are exempt.
cwd0="$(printf '%s' "$input" | grep -o '"cwd" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
if [ -n "$cwd0" ] && { [ -f "$cwd0/src/lib/mcp/server.ts" ] || [ -f "$cwd0/.claude-plugin/plugin.json" ] || [ -f "$cwd0/plugins/allui/.claude-plugin/plugin.json" ]; }; then
  exit 0
fi
# The same when the session works on those files from somewhere else: a conversation that keeps
# reading and editing the connector's source or the plugin's own files is developing allui.
selfdev="$(grep -cE 'src/lib/mcp/|allui-plugin/plugins/allui' "$transcript")"
case "$selfdev" in ''|*[!0-9]*) selfdev=0 ;; esac
[ "$selfdev" -ge 8 ] && exit 0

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
if [ "$kind" = "page" ]; then need=6; else need=1; fi
# who the page is for, as it was told to page_kit; b2b (or nothing yet) leaves every check below exactly as it was
audience="$(grep -oE '"audience": ?"(b2[bc]|cause)"' "$transcript" | tail -1 | grep -oE 'b2[bc]|cause')"
[ "$audience" = "b2c" ] && [ "$kind" = "page" ] && need=8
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

missing=""
blocks_now="$(cat "$dir/$sid.blocks" 2>/dev/null || echo 0)"
case "$blocks_now" in ''|*[!0-9]*) blocks_now=0 ;; esac
[ "$used" -ge "$need" ] || missing="${missing} Only $used allui components are in the project ($fetched fetched with get_component; fetching is not using) and it needs at least $need on the page, each with a job you can state in one line (the hero visual, the navigation, one background treatment, a text effect, tabs, a code block, cards that show the product): call page_kit, pick the blueprint, scavenge with search_components, fetch the pieces and wire them in, re-skinned to the page's colours and fonts, with each licence notice kept."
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
      missing="${missing} There is nothing on this page to look at. It carries no image or video file of its own ($assets found in the project) and not one of its $placed catalogue pieces is a scene, background, field or image treatment (${slugline:-none}). Counted on real pages at 1440 after scrolling them, every page anyone calls good carries four or more images or videos and the one page this rule was written for carried zero: it was type on a flat fill with bordered boxes on it, screen after screen. There are two ways to fix it and you need at least one. Ask the user, now and in one short list, what real material exists (photographs of the place, the people, the work or the thing; a recording or screenshots of anything running; documents, scans or reports they wrote; a dataset; a map; partners who really are partners), say what each will become on the page, and build around what comes back. Or, where there is genuinely nothing to photograph, take the page's art from the catalogue: fetch a background, scene, shader, dithered or textured field, a 3D or particle piece or an image treatment and run it at the size of a screen, re-skinned to the page's colours. A 250px strip between two blocks of text is not that. Doing neither is how this page keeps coming out flat."
    fi
    [ "$visual" -ge 1 ] || missing="${missing} Every one of the $placed catalogue pieces on this page is a working widget (${slugline:-none}) and not one of them gives the page a visual world. A table, tabs, a timeline, a form field and a slider pass a count and still ship a document on default white. Fetch at least one piece that makes it a page rather than a report: a background or scene behind the first screen, a shader, dithered or textured ground, an image treatment or gallery for real photographs, a text effect on the one headline that carries the page. Nothing in the rules licenses a plain page, and restraint means one strong idea committed to, never no idea."
  fi
  # The first screen, at every audience. b2c has a stricter version of this below (the backdrop has to be
  # a catalogue scene), so this one covers b2b and cause, where the hero used to be unprotected: the Econi
  # hero was a headline, a line of subtext and two buttons on a flat yellow fill, and nothing objected.
  if [ "$audience" != "b2c" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    herovis=0
    for h in $(src_files '<h1' | head -8); do
      grep -qE '<img|<video|<canvas|<picture|next/image|backgroundImage|background-image|allui\.vercel\.app/c/' "$h" 2>/dev/null && herovis=1
      # or it imports a component that is one
      for part in $(grep -oE 'from "[./@][^"]*"' "$h" 2>/dev/null | sed 's/from "//; s/"//'); do
        base="$(basename "$part")"
        [ -n "$base" ] || continue
        for f in $(src_files "allui\\.vercel\\.app/c/"); do
          case "$(basename "$f")" in "$base".*) grep -qiE "allui\.vercel\.app/c/[a-z0-9-]*($SCENE)" "$f" 2>/dev/null && herovis=1 ;; esac
        done
      done
    done
    [ "$herovis" -ge 1 ] || missing="${missing} The first screen is not a screen. The file that holds the headline has no image, video, canvas or catalogue scene in it, so the hero is type on a flat fill: a headline, a line of subtext and two buttons. That is not a hero at any audience, for any subject, however serious the subject is. Make the first screen fill the viewport and make the biggest thing on it something to look at rather than the headline, either the subject's own material or a catalogue background or scene running behind and around the type, re-skinned to the page."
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
  if [ "$audience" = "b2c" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    surface="$(grep -oE '"surface": ?"(app|landing)"' "$transcript" | tail -1 | grep -oE 'app|landing')"
    [ -n "$surface" ] || surface=landing
    flows="$(src_count 'IntersectionObserver|whileInView|useInView|useScroll|animation-timeline|view-timeline|scroll-timeline|ScrollTrigger|data-reveal|AnimatePresence|staggerChildren|animation-delay')"
    calm="$(src_count 'prefers-reduced-motion|useReducedMotion|reducedMotion')"
    pointer="$(src_count 'pointermove|onPointerMove|mousemove|onMouseMove|useMotionValue|onPointerEnter|whileHover')"
    [ "${flows:-0}" -ge 1 ] || missing="${missing} This page is for consumers and nothing in the project builds in as you scroll or as the screen loads. Add the motion page_kit returned: groups that fade and rise once, lists that stagger in, numbers that count up, and a few small things to touch."
    [ "${calm:-0}" -ge 1 ] || missing="${missing} The motion has no reduced-motion fallback. With prefers-reduced-motion, everything must show and nothing may move."
    [ "${pointer:-0}" -ge 1 ] || missing="${missing} Nothing in the project reacts to the pointer. Cards, buttons and the main object need hover, press and focus motion, and at least three things on the page can be dragged, toggled, scrubbed or revealed by hover."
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
    if [ "$surface" = "app" ]; then wantk=4; else wantk=6; fi
    [ "$nk" -ge "$wantk" ] || missing="${missing} Only $nk kinds of motion are in the project (${kinds# }). A consumer product needs at least $wantk across the whole of it, not only the first screen: things built (parts assemble or lists stagger in), moved (reorder, drag, shared-element transitions), drawn (paths and charts), morphed, streamed (text or logs typing), scrubbed with scroll, counted, parallaxed. Add the missing kinds from the MOTION CANDIDATES page_kit listed and the recipes, and write two to four short animations of your own for what only this product does."
    if [ "$surface" = "landing" ]; then
      stick="$(src_count 'position: ?sticky|sticky top|\bsticky\b')"
      prog="$(src_count 'scrollYProgress|useScroll|animation-timeline|view-timeline|ScrollTrigger|getBoundingClientRect\(\)\.top|--p\b')"
      { [ "${stick:-0}" -ge 1 ] && [ "${prog:-0}" -ge 1 ]; } || missing="${missing} There is no pinned scroll story. Build one section about 300vh tall with a position sticky stage whose artifact changes through three to five states as scroll progress advances, with short captions changing beside it (recipe 3 in the page_kit result)."
      sigs="$(grep -m1 'SIGNATURE CANDIDATES, objects' "$transcript" | sed 's/.*SIGNATURE CANDIDATES, objects//' | head -c 5000 | grep -oE '\[[a-z0-9-]+\] \(' | tr -d '[]( ' | sort -u)"
      bgs="$(grep -m1 'BACKGROUND CANDIDATES, scenes and fields' "$transcript" | sed 's/.*BACKGROUND CANDIDATES, scenes and fields//' | head -c 5000 | grep -oE '\[[a-z0-9-]+\] \(' | tr -d '[]( ' | sort -u)"
      got="$(grep -rhoE 'allui\.vercel\.app/c/[a-z0-9-]+' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | sed 's|.*/c/||' | sort -u)"
      if [ -n "$sigs" ]; then
        both="$(comm -12 <(printf '%s\n' "$sigs") <(printf '%s\n' "$got") | grep -c .)"
        [ "${both:-0}" -ge 1 ] || missing="${missing} None of the signature candidates page_kit listed is in the project. A signature object must be the focal visual of the first screen, filling at least half of the viewport and reacting to the pointer: fetch one with get_component (a globe, a scene, a fluid or particle field), re-skin it to the page and tie it to the product's idea. A tilt wrapper, a texture or a screenshot does not count."
      fi
      # the hero's backdrop is a catalogue scene (or the signature object itself), referenced from the file that holds the headline
      cands="$(printf '%s\n%s\n' "$sigs" "$bgs" | sort -u | grep .)"
      if [ -n "$cands" ]; then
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
      missing="${missing} The page has $placed catalogue pieces. Past about fourteen it is a pile of effects. Cut to the 8 to 14 that each carry a job, with at most eight effect pieces and one background treatment."
    fi
  fi
  if [ "$kind" = "page" ] && [ "$audience" = "cause" ] && [ "$placed" -gt 12 ]; then
    missing="${missing} The page has $placed catalogue pieces for a cause. Past about ten it reads as a campaign about itself. Cut it to the 6 to 10 that each carry a job, keep at most one effect piece and one background treatment, and give the room back to the problem, the evidence and the ask."
  fi
  if [ "$kind" = "page" ] && [ "$audience" != "b2c" ] && [ "$audience" != "cause" ] && [ "$placed" -gt 14 ]; then
    missing="${missing} The page has $placed catalogue pieces. Past about twelve it stops being a page and becomes a pile of effect demos. Cut it to the 6 to 12 that each carry a job, remove any second background treatment or stacked texture, and make every section show the product."
  fi
  # a subject that makes something has to show it being made. The style page_kit was given is the subject
  # in a few words, and it is the same string the connector keys the building layer off, so the two agree.
  BUILDS='assembl|exploded view|construct(ion|or)\b|fabricat|manufactur|hardware|3-?d print|\bcad\b|\bpcb\b|circuit board|semiconductor|silicon|\brobot|\bdrone|machine shop|machining|\bcnc\b|\blathe\b|welding|woodwork|carpentr|joinery|furniture|flat ?pack|model kit|kit car|architect|contractor|builder|house build|home build|renovat|retrofit|prefab|factory|foundry|workshop|maker ?space|prototyp|\brig\b|\bengine\b|satellite|rocket|aerospace|mechanical|electronics|solder|firmware|\biot\b|sensor|\bdevice|wearable|appliance|instrument|bicycle|\bbike\b|\bcar\b|boat|watch ?making|luthier|ceramic|textile|\bloom\b|print shop|letterpress|bindery|brewery|distiller|bakery|kitchen build'
  kstyle="$(grep -oE '"style": ?"[^"]{0,200}"' "$transcript" | tail -1 | sed 's/.*: *"//; s/"$//')"
  builds=0
  printf '%s' "$kstyle" | grep -qiE "$BUILDS" && builds=1
  if [ "$builds" -eq 1 ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    asm=0
    for f in $(src_files 'translate3d|rotateX|rotateY|perspective\(|preserve-3d|exploded|assembl'); do
      grep -qE 'transitionDelay|animation-delay|transition-delay|--i\b|--o\b|--p\b|stagger|scrollYProgress|useScroll|data-step|ScrollTrigger' "$f" 2>/dev/null && asm=$((asm + 1))
    done
    [ "$asm" -ge 1 ] || missing="${missing} This subject makes something ($kstyle) and nothing on the page shows it being made. Every thing it makes gets its own detailed assembly animation, and that animation is the section rather than a decoration in it: the real parts taken from the user's bill of materials, drawings, CAD files or photographs (ask for them if they are not to hand, and never assemble an invented object out of rounded rectangles), eight or more parts or stages arriving in the order the thing is really put together, spanning two thirds of the container with each part named as it lands, scrubbed by scroll or steppable and replayable rather than run once by a timer, transform and opacity at 60fps with a 40 to 80ms stagger and a settle, depth so it reads as an object, and the finished object shown assembled under reduced motion. Search the catalogue for assembly, exploded view, 3D, parts and product reveal first and use a piece per object where one fits; write it from recipe 14 only where the library has nothing close."
  fi
  # the render check: the running page opened in a real browser and measured, not just described. It has to
  # have run, its last verdict has to be PASS, and the project must not have changed since that pass.
  verdict="$(grep -oE '(content|text)":"ALLUI RENDER CHECK: (PASS|FAIL|UNAVAILABLE)' "$transcript" | tail -1 | grep -oE 'PASS|FAIL|UNAVAILABLE')"
  root="$(cd "$(dirname "$0")/.." && pwd)"
  surf="$(grep -oE '"surface": ?"(app|landing)"' "$transcript" | tail -1 | grep -oE 'app|landing')"
  [ -n "$surf" ] || surf=landing
  runit="node '$root/scripts/check-page.mjs' http://localhost:PORT --audience ${audience:-b2b} --surface $surf"
  case "$verdict" in
    PASS)
      passline="$(grep -nE '(content|text)":"ALLUI RENDER CHECK: PASS' "$transcript" | tail -1 | cut -d: -f1)"
      case "$passline" in ''|*[!0-9]*) passline=0 ;; esac
      edited="$(awk -v n="$passline" 'NR>n' "$transcript" | grep -E '"name":"(Edit|Write|MultiEdit)"' | grep -cvE 'file_path":"[^"]*\.(md|txt|lock|json)"')"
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
      missing="${missing} The rendered page was never measured. Start the built app and run the render check without piping its output: $runit . It fails on sideways scroll, small text or tap targets on a phone, em dashes, placeholders, dead links, broken images or fonts, unreadable text and, for a consumer page, more than 300 words, a flat first screen, a hero that ignores the pointer, no pinned story or screens without motion. Fix every FAIL, run it again until it prints PASS, then look at the screenshots it lists."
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
{"decision":"block","reason":"Not finished.$missing Do not stop. Catalogue components are exempt from the style bans and a project ban list never shrinks the catalogue, but a page is 6 to 12 pieces that each do a job, not as many effects as fit."}
JSON
  exit 0
fi

if [ "$kind" = "page" ] && [ ! -e "$dir/$sid.review" ]; then
  : > "$dir/$sid.review"
  drawtext=""
  [ -n "$draw" ] && drawtext="the starting draw was ${draw} Compare your page with it on all five axes: changing every one means you ignored it, and every change needs a reason from the product. Dark ground, dithered hero, serif headline and orange accent together is the recipe to avoid by reflex."
  IFS= read -r -d '' review <<JSON || true
{"decision":"block","reason":"Final review before you finish. Check your own work as a picky art director would, fix what you find, then finish with a short report. (0) The bar. Compare the page with Linear, Vercel, Supabase, Resend, Cursor and Clerk, which show the real product in nearly every section on one calm system. Is each section built around the subject's real artifact at real scale (two thirds of the container, text 14px or more at 1440, the prose a caption)? A section whose only content is an effect, a texture, an embossed or ghosted wordmark or a placeholder image is not finished, and thumbnail-sized UI proves nothing. If the subject has nothing built yet, its artifacts are the method and the evidence, never a drawing of the thing: no hand-written SVG chart or illustration standing in for a photograph or an interface, no counter animating a number that has not happened even where the label calls it a plan or a target, and no section filled with an effect because there was nothing to put in it. Label the tense in the words on the page, and tell the user which sections are waiting on real material from them. Do neighbouring sections share a composition, or is it the default skeleton (nav, tight headline with two buttons, stat strip, alternating small heading and card, FAQ, dark band repeating the hero)? Vary it. Is it seven to nine sections, one idea each, in a story (the claim with the product, proof, three to five chapters, how it fits in, one close)? (0b) What there is to look at. Count the image and video files the finished page actually loads. Real pages carry four or more; a page with none has never once been good, and the page this check was written for carried zero. If the count is low, the fix is not fewer words, it is more to look at: ask the user for the subject's own photographs, footage, screenshots, scans or documents, or run a catalogue background, scene, shader, dithered field, 3D piece or image treatment at the size of a screen. Then name each screen's composition in one word, from full bleed, split to the edge, stage, statement, index and inset. At least four of the six appear, none runs twice in a row, and the first screen fills the viewport with something other than the headline as its biggest element. If you cannot name which one a section is, it is a row: heading, paragraph, bordered box, flat fill, and seven rows stacked is a document with a logo on it. Check the ground too: one ground with material in it, inverted at most once for a chapter that earns it, never flat fills alternating down the page, which read as separately generated sections pasted together. And no sticky stage taller than what changes inside it: 300vh around a line of text in a box is two thousand pixels of nothing. (1) The budget. List the effect pieces on the page (shader, dither, halftone, grain, paper, emboss, 3D, particles, cursor reactions, text effects, marquees). More than three, or two background treatments, or stacked textures, means cut until a section that looks finished without its effect has none. Every remaining piece has a job you can state in one line. (2) One system, chosen from the subject: one ground and one accent (warm cream with a terracotta, rust or orange accent, a serif headline and a dithered dark hero is the look generated pages now share and only about 2% of real sites use it, so keep it only if the product calls for it and you can say why),  one type pair, one radius, one border, one shadow, one easing, one spacing scale; the ground colour changes at most twice; every fetched piece is re-skinned to it. (3) The squint test: view the full-page screenshot at a quarter of its size. One family or six different sites? A rhythm of big and quiet? One focal point per screen? If it reads as a jungle of blocks, fix the structure, not the details. (4) Nothing collides: floating pieces never cover text, a headline never touches an image, its own lines never touch each other (line-height 1.1 or more, so a q, p or g does not run into the line below), screenshots are legible and never dithered or tinted into mush; check 1440, 1024, 768 and 390px. (5) Direction: $drawtext you looked at real sites with search_references and chose headline voice, weight, size, alignment, theme, density, radius and medium on purpose, with at least four moved away from your last build; if the project already had a page, this one is clearly different and you did not say it was already built. (6) Fonts: not the default pile, the faces loaded, headings mostly weight 300 to 600. (7) The words: reread every headline, subtitle and button aloud; no slogans, three fragments in a row, buzzwords, invented numbers or logos, or generic buttons. (8) Pixels at 100% zoom on desktop and 390px: nothing clips or scrolls sideways, tap targets are 44px, body text is 16px or more, light and dark both readable, reduced motion respected. (9) Anything you would report as not met and could fix is not allowed to ship as a caveat. Fix it now, rebuild, look again. (10) List every catalogue component with its page link and its one-line job, and name any slot you filled yourself. Only say it is verified for what you actually looked at."}
JSON
  review="${review%$'\n'}"
  if [ "$audience" = "cause" ]; then
    review="${review%\"\}}"
    review="${review} (11) The cause check, for this nonprofit, campaign or advocacy page. This page is not selling a product and is not a consumer app: polish here means being believed. (a) The problem is the hero, in concrete words a sceptic would accept: who, where, and what it costs them. Not the organisation's name over a field of texture, and not a mission statement. (b) Every claim traces to something named on the page: a figure with its source, a document, a photograph, a partner, a place. A claim with nothing behind it comes off. (c) The stage is honest. If the work has not started, the page says so in its own words and is exact about the method and about what the first pilot will test. No results it has not got. (d) The ask is reachable from the header, once in the body and once at the end, worded as what happens next, and a form on the page sends somewhere real. (e) Motion only where it carries meaning: things settle in as they arrive, a figure counts up only when it is real and sourced, a line draws because it explains something. Nothing loops, follows the cursor, scrambles or types itself. At most one effect piece and one background treatment on the whole page, neither behind body copy. (f) 6 to 10 catalogue pieces, working parts rather than effects: navigation, a timeline for the method, tabs for the chapters, cards of real items, a map, a form, a gallery of real photographs. (g) The words are plain. No empowering, no transforming lives, no together we can. Say the number, the place and the date. (h) It is a public page asking for help, so accessibility is not optional: 4.5:1 contrast, 44px targets, 16px body, a visible focus ring, full keyboard use, reduced motion respected, and it reads on an old phone.\"}"
  fi
  if [ "$audience" = "b2c" ]; then
    review="${review%\"\}}"
    if [ "${surface:-landing}" = "app" ]; then
      review="${review} (11) Engagement for the inside of this consumer product. Required, and not allowed to ship as a caveat. (a) Things build in: lists and cards stagger in, charts draw, numbers count up, skeletons resolve into content. (b) Things move: rows reorder with a slide when sorted, filtered or dragged, panels and tabs morph between states, and moving between views keeps the shared element in place. (c) Every action answers: a press has feedback, a success draws its check, a toast slides in and out, a save settles at once, an error recovers gently, and empty and loading states carry a small animated illustration with one human line. (d) The data feels alive: sparklines draw, progress eases, hover reveals the detail, and one moment celebrates in under a second. (e) The pointer is heard: hover, press and focus have motion on cards and buttons. (f) At least four kinds of motion appear across the screens, most from the library and at most four short animations of your own for what only this product does, on top of catalogue pieces and never instead of them. (g) 150 to 350ms, transform and opacity, one easing, nothing loops or pulses outside the product artifact, and reduced motion shows everything still. Use the screens, not just look at them: sort a list, add an item, switch a tab, trigger an error and a success, and screenshot frames during the movement. No more words than before.\"}"
    else
      review="${review} (11) Engagement, for this consumer audience, on the whole page and not only the hero. Required, and not allowed to ship as a caveat. (a) The first screen's focal visual is a signature object (a globe, a scene, a fluid or particle field) filling at least half of the viewport and reacting to the pointer, tied to the product's idea; a tilt wrapper, a texture or a screenshot is not one, and the product's interface comes second as the playable demo. (b) The hero's backdrop is a catalogue scene or field, never a grid, dots or a flat tint. (c) One pinned scroll story, about 300vh tall with a sticky stage, changes the artifact through three to five states as scroll advances. (d) Every section has its own defining motion, different from its neighbours, and at least six kinds appear across the page: things built (parts assemble into place), moved (reorder, drag, snap), drawn (paths and charts), morphed, streamed (text or logs typing), scrubbed with scroll, counted, parallaxed, revealed. Most come from the library, plus two to four short animations of your own for what only this product does, never instead of catalogue pieces. (e) At least three things can be dragged, toggled, scrubbed or revealed by hover, each showing a real result. (f) Every section has a different archetype from its neighbours, at most one is a headline beside a card, and a text block followed by a screenshot is not a section. (g) The accent is used at scale at least twice so colour is a moment and the page does not read as a white document. (h) The visible copy, counted in the browser with the main element's innerText (which includes collapsed and offscreen panels), is 300 words or fewer, reached by replacing text with something to touch and never by stripping sections bare: more motion, not more words. (i) Three to five small delights tied to the product, none covering text, and nothing glows, pulses or auto-scrolls outside the product artifact. (j) Reduced motion shows everything still. Test it by scrolling in steps and screenshotting frames (a full-page screenshot shows a pinned story as a blank gap): the pinned artifact must differ between frames, the hero object must respond when the pointer moves over it, and each section must show its own motion. A page that still reads as text beside a screenshot, section after section, is not finished.\"}"
    fi
  fi
  if [ "${builds:-0}" -eq 1 ]; then
    review="${review%\"\}}"
    review="${review} Also the assembly check, because this subject makes something. Count the parts in each assembly animation: eight or more, and are they the product's real parts, named from the user's own bill of materials, drawings, CAD files or photographs rather than invented shapes? Is the order the order it is really put together, chassis before board before case before screws, so that someone who knows the product would not wince? Is there one animation per thing the subject makes, each specific to that thing and different from the others, or did one get reused? Does each assembly span two thirds of its container and lead its screen, with the prose as a caption and each part named as it lands? Can the visitor drive it, by scroll or by stepping and replaying, instead of it running once off screen? Is it transform and opacity only, 60fps, a 40 to 80ms stagger, a settle at the end, nothing looping once it is together, a frame under 2ms, and the finished object shown assembled with the stages listed under reduced motion? Screenshot frames through the section: each frame shows visibly more of the object than the last and the final frame is the finished thing. A page about making things that never shows anything being made is not finished.\"}"
  fi
  printf '%s\n' "$review"
  exit 0
fi
exit 0
