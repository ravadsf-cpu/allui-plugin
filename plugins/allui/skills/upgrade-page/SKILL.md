---
name: upgrade-page
description: Upgrade an existing page or site with allui components: add animated backgrounds, text effects, a better hero, cursor effects and animated cards, and remove generic or vibe-coded styling. Use when the user runs /allui:upgrade-page or asks to make an existing page more striking or animation-rich.
argument-hint: "[which page or folder to upgrade, and the feel you want]"
---

# Upgrade an existing page with allui

Target: $ARGUMENTS

1. **Audit first.** Read the page and its styles. List what is flat or generic: a plain background, a static headline, an unremarkable hero, cards with no motion, small all-caps labels above titles, invented stats or fake logos, gradient text, purple gradients, pulsing dots.
2. **Get the kit.** Call `page_kit` with the subject and mood as `style`. Choose replacements for the weak slots, following the `use-allui` component budget: a signature background, at least two text effects, a hero treatment, a cursor or hover piece, animated cards or a bento grid, a marquee where it fits, an interactive nav or button.
3. **Fetch and wire in** every pick with `get_component`, keeping each licence notice. Keep the user's copy, brand colours, fonts and layout; change only what the audit flagged, and tell the user if a change touches their layout.
4. **Remove the tells** listed in `use-allui` (all-caps eyebrow labels above titles first).
5. **Verify** by building, running and looking at the page at desktop and 390px width. Report each change, the components used with page links, and anything you could not check.
