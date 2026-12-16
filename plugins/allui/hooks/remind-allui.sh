#!/usr/bin/env bash
# UserPromptSubmit: when a prompt looks like a UI request, add the allui rules to Claude's context
# (plain stdout is added as context) and record that this session has a UI task, so the Stop hook
# can check the work. For a page or site it also adds the standing orders, so the user never has to
# type "make it really cool, rebuild it from scratch, install, run it". Silent for everything else.
input="$(cat)"
PAGE='landing ?page|web ?site|home ?page|\bsite\b|\bpage\b|redesign|restyle|dashboard|make .* (look|cool|better)|portfolio|\bblog\b|storefront|\bshop\b'
UI="$PAGE|hero|navbar|nav ?bar|pricing|ui component|user interface|animated|animation|background|\bUI\b|\bcomponents?\b|section|footer|testimonial|frontend|front-end|landing"
MAKE='(build|make|create|design|generate|write|give me|need|want|do) .{0,40}(\bapp\b|\bweb ?app\b|page|site|website|dashboard|portfolio|store|shop|blog|brand|product)'
if printf '%s' "$input" | grep -qiE "$UI|$MAKE"; then
  kind=piece
  if printf '%s' "$input" | grep -qiE "$PAGE|$MAKE"; then kind=page; fi
  sid="$(printf '%s' "$input" | grep -o '"session_id" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
  if [ -n "$sid" ]; then
    dir="${TMPDIR:-/tmp}/allui-guard"; mkdir -p "$dir"
    # a page outranks a piece; never downgrade a page task
    if [ "$(cat "$dir/$sid.task" 2>/dev/null)" != "page" ]; then printf '%s' "$kind" > "$dir/$sid.task"; fi
    # every new request is checked afresh: a long session must not carry "already blocked" or
    # "already reviewed" over from the last one
    rm -f "$dir/$sid.blocks" "$dir/$sid.review" "$dir/$sid.rebuild" "$dir/$sid.fonts"
    cwd="$(printf '%s' "$input" | grep -o '"cwd" *: *"[^"]*"' | head -1 | sed 's/.*: *"\(.*\)"/\1/')"
    # a rebuild has to look different, so remember which font families the page has right now
    if printf '%s' "$input" | grep -qiE 'rebuild|redo|re-do|from scratch|start over|nothing like|look different|different from|try again|once more|again'; then
      : > "$dir/$sid.rebuild"
      if [ -n "$cwd" ] && [ -d "$cwd" ]; then
        grep -rhozE --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.mjs' --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git --exclude-dir=dist 'import[^;]*next/font/google' "$cwd" 2>/dev/null | tr '\0' '\n' | grep -oE '\b[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*\b' | sort -u > "$dir/$sid.fonts"
      fi
    fi
  fi
  cat <<'MSG'
allui rules for this UI task. The user wants an art-directed, animation-rich, interactive result built heavily from the allui catalogue (about 1,300 components, every one quality-checked and every one yours to use), not a plain text-and-boxes page that looks AI-generated.
MSG
  if [ "$kind" = "page" ]; then
    cat <<'MSG'
Standing orders for a page or site request, even a vague one. The user never has to repeat these: (a) make it really cool: art-directed, animation-rich, interactive, with real texture, shader, dither or glass behind it; (b) build it from scratch: replace the existing page instead of patching it, unless the user said to edit or keep it; (c) install the dependencies; (d) build and run it; (e) look at it, desktop and 390px, light and dark, before you say it is done; (f) if the project already has a page from an earlier allui build and the user asks again, that is a request for a new design: rebuild it going somewhere different (new type, theme, layout and medium), and never answer that it is already built.
MSG
  fi
  cat <<'MSG'
1. Break your autopilot. Your first instinct is a stock layout: a small all-caps label above a headline, a glowing or gradient headline, a pill badge, two buttons, a trusted-by strip, three identical icon cards, and the same bold Inter or Geist headline in every project. Name the stock version you would write for each section and do not write it; use a catalogue piece or a different structure.
2. Catalogue components are exempt from the style bans: glow, bloom, aurora, gradients, blur, glass and orbs are fine inside them. Never skip or filter a component for its style, and a project ban list never shrinks the catalogue.
3. The bans are for what YOU write: no glow, bloom, aurora, light orbs, blurred blobs or gradient backgrounds (use a catalogue background); no all-caps tracked labels above titles; no glow or shadow behind letters; no gradient text; no pulsing dots; no invented stats or fake logos; no emoji icons; no generic button copy; no em dashes.
MSG
  if [ "$kind" = "page" ]; then
    cat <<'MSG'
4. Look at how real sites differ before you decide anything. Call search_references with the project's own category (then a neighbouring one, then once with no filter and a seed) and read at least 15 results: it reports what thousands of real product sites actually ship (headline face, weight, size, tracking, leading, alignment, theme, button radius, motion). They differ widely, and so must you. Settle these on purpose, each from this project's audience, subject and brand and never from habit: headline voice (newspaper serif, literary serif, grotesk, mono, script, condensed, slab, pixel), weight, case and size (40px to over 200px), alignment, theme (dark, light, a coloured ground), density, corner radius (square to pill), and the main medium (shader, canvas, video, photography, or type alone). Name your choice on each axis and move at least four of them away from your last build and away from the most common answer in the survey. It is evidence, not a template: never copy a site.
5. Fonts: choose them yourself, per project, never the default pile (Inter, Geist, Space Grotesk, DM Sans, Poppins, Montserrat, Roboto, Playfair Display, Instrument Serif) and never one thick bold sans headline. Call search_fonts with a fresh seed for this project (its name plus today's date) and a kind (serif, hand, display, mono, sans, slab), read well past the first page, and pick from what comes back, not from memory: all 1,796 families load with next/font/google. Characters to consider: a New York Times style newspaper serif, a literary or high-contrast serif, a cursive or script accent, a quirky or humanist grotesk, a condensed face, a pixel or mono face, a slab. They describe a character and are not a pick list: a family you reach for first out of habit is the wrong one, and if the project already has a page, do not reuse any family from it. Pair on purpose. Headlines are usually weight 300 to 600; 800 and 900 only if the face was drawn for it. A condensed or fat display face in capitals at poster size is the same thick headline in a different coat: use sentence case, and capitals only where the subject calls for them. Colours come from the project's own brand.
6. Components: call page_kit with the subject and mood as style, then scavenge: more searches, and search_components with compact true over whole categories. Look at 60+ candidates. Use at least 15 components (no upper limit): a texture, shader, glass or 3D background, a hero, two or more text effects, an image treatment, a cursor or hover piece, animated cards, a marquee where it fits, an interactive nav or button. Fetch every pick with get_component. Do not hand-draw substitutes. Keep every licence notice.
7. Make it one piece, not a stack of templates: one background running behind the whole page; every fetched component re-coloured with the page's own palette and set in the page's fonts (keep its motion); sections overlapped and handed off, not boxed and divided; one easing curve and one pointer and scroll source for every effect.
8. The words: write from the project's real README, code and facts. A headline is one specific claim in nine words or fewer. No slogans, no three short fragments in a row, no "not X, it's Y", no buzzwords, no "Get started". Buttons name what happens next. Read every line aloud.
9. Before you finish, check your own work: build and run it, look at screenshots at desktop and 390px in light and dark at 100% zoom, find overlapping or clipped text, find fonts that did not load, find components still in their original colours, and reread the copy. You will be stopped from finishing if you skipped the real-site lookup, the build, the look or the 15 components, and once for a final review.
MSG
  else
    cat <<'MSG'
4. For a single component, search the catalogue first (search_components), fetch the best fit with get_component, and dress it in the project's colours and fonts. Keep its licence notice and verify it at desktop and 390px.
MSG
  fi
fi
exit 0
