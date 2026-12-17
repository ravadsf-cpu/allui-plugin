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
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  placed="$(grep -rhoE 'allui\.vercel\.app/c/[a-z0-9-]+' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --include='*.html' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=dist --exclude-dir=build --exclude-dir=.git "$cwd" 2>/dev/null | sort -u | wc -l | tr -d ' ')"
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
audience="$(grep -oE '"audience": ?"b2[bc]"' "$transcript" | tail -1 | grep -oE 'b2[bc]')"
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

missing=""
[ "$used" -ge "$need" ] || missing="${missing} Only $used allui components are in the project ($fetched fetched with get_component; fetching is not using) and it needs at least $need on the page, each with a job you can state in one line (the hero visual, the navigation, one background treatment, a text effect, tabs, a code block, cards that show the product): call page_kit, pick the blueprint, scavenge with search_components, fetch the pieces and wire them in, re-skinned to the page's colours and fonts, with each licence notice kept."
if [ "$kind" = "page" ]; then
  [ "$surveyed" -ge 1 ] || missing="${missing} It never looked at how real sites differ. Call search_references with the project's category, a neighbouring one and an unfiltered seeded search, read at least 15 results, then name your choice for headline voice, weight, size, alignment, theme, density, corner radius and medium, moving at least four away from your last build and from the most common answer in the survey. If the tool is unavailable, say so."
  [ -n "$audience" ] || missing="${missing} You never told page_kit who the page is for. Call page_kit again with audience set to b2b or b2c (b2b when the buyer is an organisation: team seats, admin, procurement, compliance or company systems; b2c for individuals, hobbyists, creators, students, consumers, local venues and free tools made for people) and follow what it returns."
  [ "$built" -ge 1 ] || missing="${missing} It never built the project. Install dependencies and run the build, fix what it reports, then run the app."
  if [ "$kind" = "page" ] && [ -n "$draw" ] && [ "${ledger:-0}" -lt 1 ]; then
    missing="${missing} You never wrote the Draw ledger. page_kit gave this project a starting draw (${draw}). Write one line each for headline, theme, ground, accent and alignment: the draw's value, yours, and kept or changed because, with a reason from this product and its audience. If you changed all five, you ignored it: reconsider before you build."
  fi
  if [ "$audience" = "b2c" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
    flows="$(grep -rlE 'IntersectionObserver|whileInView|useInView|useScroll|animation-timeline|view-timeline|scroll-timeline|ScrollTrigger|data-reveal' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | wc -l | tr -d ' ')"
    calm="$(grep -rlE 'prefers-reduced-motion|useReducedMotion|reducedMotion' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | wc -l | tr -d ' ')"
    [ "${flows:-0}" -ge 1 ] || missing="${missing} This page is for consumers and nothing in the project makes content arrive as you scroll. Add the engagement layer page_kit returned: groups that fade and rise once as they enter, a pinned artifact whose state changes as short steps pass it, numbers that count up when seen, and a few small things to touch."
    [ "${calm:-0}" -ge 1 ] || missing="${missing} The motion has no reduced-motion fallback. With prefers-reduced-motion, everything must show and nothing may move."
    stick="$(grep -rlE 'position: ?sticky|sticky top|\bsticky\b' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | wc -l | tr -d ' ')"
    prog="$(grep -rlE 'scrollYProgress|useScroll|animation-timeline|view-timeline|ScrollTrigger|getBoundingClientRect\(\)\.top|--p\b' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | wc -l | tr -d ' ')"
    pointer="$(grep -rlE 'pointermove|onPointerMove|mousemove|onMouseMove|useMotionValue|onPointerEnter' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | wc -l | tr -d ' ')"
    { [ "${stick:-0}" -ge 1 ] && [ "${prog:-0}" -ge 1 ]; } || missing="${missing} There is no pinned scroll story. Build one section about 300vh tall with a position sticky stage whose artifact changes through three to five states as scroll progress advances, with short captions changing beside it (recipe 3 in the page_kit result)."
    [ "${pointer:-0}" -ge 1 ] || missing="${missing} Nothing in the project reacts to the pointer. The hero needs a signature object the visitor can operate or that follows the cursor or a finger, and at least three things on the page can be dragged, toggled, scrubbed or revealed by hover."
    sigs="$(grep -m1 'SIGNATURE CANDIDATES, objects' "$transcript" | sed 's/.*SIGNATURE CANDIDATES, objects//' | head -c 5000 | grep -oE '\[[a-z0-9-]+\] \(' | tr -d '[]( ' | sort -u)"
    if [ -n "$sigs" ]; then
      got="$(grep -rhoE 'allui\.vercel\.app/c/[a-z0-9-]+' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --include='*.css' --include='*.vue' --include='*.svelte' --include='*.astro' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist "$cwd" 2>/dev/null | sed 's|.*/c/||' | sort -u)"
      both="$(comm -12 <(printf '%s\n' "$sigs") <(printf '%s\n' "$got") | grep -c .)"
      [ "${both:-0}" -ge 1 ] || missing="${missing} None of the signature candidates page_kit listed is in the project. A signature object must be the focal visual of the first screen, filling at least half of the viewport and reacting to the pointer: fetch one with get_component (a globe, a scene, a fluid or particle field), re-skin it to the page and tie it to the product's idea. A tilt wrapper, a texture or a screenshot does not count."
    fi
    lastsay="$(grep '"type":"assistant"' "$transcript" | grep '"type":"text"' | tail -1)"
    if printf '%s' "$lastsay" | grep -qi 'not met' && printf '%s' "$lastsay" | grep -qiE 'scroll|pinned|signature|animat|interactiv|hero'; then
      missing="${missing} Your report lists engagement items as not met. Build them now instead of shipping them as caveats: a pinned scroll story, a signature object in the hero, scroll choreography, and three things to operate."
    fi
    if [ "$placed" -gt 16 ]; then
      missing="${missing} The page has $placed catalogue pieces. Past about fourteen it is a pile of effects. Cut to the 8 to 14 that each carry a job, with at most six effect pieces and one background treatment."
    fi
  fi
  if [ "$kind" = "page" ] && [ "$audience" != "b2c" ] && [ "$placed" -gt 14 ]; then
    missing="${missing} The page has $placed catalogue pieces. Past about twelve it stops being a page and becomes a pile of effect demos. Cut it to the 6 to 12 that each carry a job, remove any second background treatment or stacked texture, and make every section show the product."
  fi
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
{"decision":"block","reason":"Final review before you finish. Check your own work as a picky art director would, fix what you find, then finish with a short report. (0) The bar. Compare the page with Linear, Vercel, Supabase, Resend, Cursor and Clerk, which show the real product in nearly every section on one calm system. Is each section built around the subject's real artifact at real scale (two thirds of the container, text 14px or more at 1440, the prose a caption)? A section whose only content is an effect, a texture, an embossed or ghosted wordmark or a placeholder image is not finished, and thumbnail-sized UI proves nothing. Do neighbouring sections share a composition, or is it the default skeleton (nav, tight headline with two buttons, stat strip, alternating small heading and card, FAQ, dark band repeating the hero)? Vary it. Is it seven to nine sections, one idea each, in a story (the claim with the product, proof, three to five chapters, how it fits in, one close)? (1) The budget. List the effect pieces on the page (shader, dither, halftone, grain, paper, emboss, 3D, particles, cursor reactions, text effects, marquees). More than three, or two background treatments, or stacked textures, means cut until a section that looks finished without its effect has none. Every remaining piece has a job you can state in one line. (2) One system, chosen from the subject: one ground and one accent (warm cream with a terracotta, rust or orange accent, a serif headline and a dithered dark hero is the look generated pages now share and only about 2% of real sites use it, so keep it only if the product calls for it and you can say why),  one type pair, one radius, one border, one shadow, one easing, one spacing scale; the ground colour changes at most twice; every fetched piece is re-skinned to it. (3) The squint test: view the full-page screenshot at a quarter of its size. One family or six different sites? A rhythm of big and quiet? One focal point per screen? If it reads as a jungle of blocks, fix the structure, not the details. (4) Nothing collides: floating pieces never cover text, a headline never touches an image, its own lines never touch each other (line-height 1.1 or more, so a q, p or g does not run into the line below), screenshots are legible and never dithered or tinted into mush; check 1440, 1024, 768 and 390px. (5) Direction: $drawtext you looked at real sites with search_references and chose headline voice, weight, size, alignment, theme, density, radius and medium on purpose, with at least four moved away from your last build; if the project already had a page, this one is clearly different and you did not say it was already built. (6) Fonts: not the default pile, the faces loaded, headings mostly weight 300 to 600. (7) The words: reread every headline, subtitle and button aloud; no slogans, three fragments in a row, buzzwords, invented numbers or logos, or generic buttons. (8) Pixels at 100% zoom on desktop and 390px: nothing clips or scrolls sideways, tap targets are 44px, body text is 16px or more, light and dark both readable, reduced motion respected. (9) Anything you would report as not met and could fix is not allowed to ship as a caveat. Fix it now, rebuild, look again. (10) List every catalogue component with its page link and its one-line job, and name any slot you filled yourself. Only say it is verified for what you actually looked at."}
JSON
  review="${review%$'\n'}"
  if [ "$audience" = "b2c" ]; then
    review="${review%\"\}}"
    review="${review} (11) Engagement, for this consumer audience. Required, and not allowed to ship as a caveat. (a) The first screen's focal visual is a signature object (a globe, a scene, a fluid or particle field) filling at least half of the viewport and reacting to the pointer, tied to the product's idea; a tilt wrapper, a texture or a screenshot is not one, and the product's interface comes second as the playable demo. (b) One pinned scroll story, about 300vh tall with a sticky stage, changes the artifact through three to five states as scroll advances. (c) Every other section flows in once as it arrives, at least two layers move at different speeds, and one oversized word or number scales or travels with scroll, and the accent is used at scale at least twice so colour is a moment and the page does not read as a white document. (d) At least three things can be dragged, toggled, scrubbed or revealed by hover, each showing a real result. (e) Every section has a different archetype from its neighbours, at most one is a headline beside a card, and a text block followed by a screenshot is not a section. (f) The visible copy, counted in the browser with the main element's innerText (which includes collapsed and offscreen panels), is 300 words or fewer, reached by replacing text with something to touch and not by stripping sections bare. (g) Three to five small delights tied to the product, none covering text, and nothing glows, pulses or auto-scrolls outside the product artifact. (h) Reduced motion shows everything still. Test it by scrolling in steps and screenshotting frames (a full-page screenshot shows a pinned story as a blank gap): the pinned artifact must differ between frames and the hero object must respond when the pointer moves over it. A page that still reads as text beside a screenshot, section after section, is not finished.\"}"
  fi
  printf '%s\n' "$review"
  exit 0
fi
exit 0
