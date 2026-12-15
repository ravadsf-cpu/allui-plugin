---
name: upgrade-page
description: Upgrade an existing page or site with allui components: add dither, halftone and shader backgrounds, text effects, image effects, a better hero, cursor effects and animated cards, and remove generic or vibe-coded styling. Use when the user runs /allui:upgrade-page or asks to make an existing page more striking or animation-rich.
argument-hint: "[which page or folder to upgrade, and the feel you want]"
---

# Upgrade an existing page with allui

Target: $ARGUMENTS

1. **Audit first.** Read the page, its styles and the project's rules (`CLAUDE.md`) to learn the brand. List what is flat or generic: a plain background, a static headline, a weak hero, no image treatment, cards with no motion, hand-drawn placeholder art, small all-caps labels above titles, invented stats or fake logos.
2. **Scavenge.** Call `page_kit` with the subject and mood as `style`, then scavenge with at least five more searches and compact browsing of whole categories. Follow the `use-allui` budget: at least 15 catalogue components, with a texture, shader, glass or 3D background, a hero treatment, two or more text effects, an image treatment, a cursor or hover piece, animated cards, a marquee where it fits, and an interactive nav or button. Catalogue components are exempt from style rules; never skip one for its look.
3. **Fetch and wire in** every pick with `get_component`, keeping each licence notice. Replace hand-drawn placeholder visuals with real catalogue pieces. Keep the user's copy, brand colours and fonts; tell the user if a change touches their layout.
4. **Remove the tells** listed in `use-allui` (all-caps eyebrow labels above titles first).
5. **Verify** by building, running and looking at the page at desktop and 390px width. Report each change, the components used with page links, and anything you could not check.
