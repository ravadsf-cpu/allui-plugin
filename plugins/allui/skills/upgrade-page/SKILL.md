---
name: upgrade-page
description: Upgrade an existing page or site with allui components: add dither, halftone and shader backgrounds, text effects, image effects, a better hero, cursor effects and animated cards, and remove generic or vibe-coded styling. Use when the user runs /allui:upgrade-page or asks to make an existing page more striking, without turning it into a pile of effects.
argument-hint: "[which page or folder to upgrade, and the feel you want]"
---

# Upgrade an existing page with allui

Target: $ARGUMENTS

1. **Audit first.** Read the page, its styles and the project's rules (`CLAUDE.md`) to learn the brand. List what is flat or generic: a plain background, a static headline, a weak hero, no image treatment, cards with no motion, hand-drawn placeholder art, small all-caps labels above titles, invented stats or fake logos.
2. **Look at real sites, then scavenge.** Call `search_references` for the project's category and a neighbour (15 or more results) to see how widely real sites differ before you decide how far to change the type, theme and layout; do not copy any one. Then call `page_kit` with the subject and mood as `style`, then scavenge for the jobs the page has with more searches and compact browsing of whole categories. Follow the `use-allui` bar and budget: 6 to 12 catalogue pieces that each have a job, the real product shown in every section, one system, one background treatment, no stacked textures. Catalogue components are exempt from style rules; never skip one for its look.
3. **Fetch and wire in** every pick with `get_component`, keeping each licence notice. Set each piece in the page's own colours and fonts so it belongs, and keep it to one background treatment instead of stacking textures. If the existing fonts are a default (Inter, Geist, Space Grotesk) and the user has not asked to keep them, suggest a distinctive pairing as described in `use-allui`. Replace hand-drawn placeholder visuals with real catalogue pieces, and if the subject has nothing of its own to show, ask the user what real material exists rather than drawing it ("Nothing shipped yet" in `use-allui`). Keep the user's copy, brand colours and fonts; tell the user if a change touches their layout.
4. **Remove the tells** listed in `use-allui` (all-caps eyebrow labels above titles first), and rewrite any copy that reads as machine-written (slogans, three short fragments in a row, buzzwords, "Get started") from the project's real facts.
5. **Verify** by building, running, running `node "${CLAUDE_PLUGIN_ROOT}/scripts/check-page.mjs" http://localhost:PORT --audience b2b-or-b2c-or-cause` until it prints PASS, and looking at the page at desktop and 390px width, plus a full-page screenshot at a quarter size for the squint test. Report each change, the components used with page links, and anything you could not check.
