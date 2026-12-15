---
name: build-page
description: Build a complete, art-directed, animation-rich landing page or website from the allui component catalogue. Use when the user runs /allui:build-page or asks for a full page or site.
argument-hint: "[what the page is for, e.g. landing page for a coffee roaster]"
---

# Build a full page from allui components

The user wants: $ARGUMENTS

Follow the `use-allui` skill completely: break your autopilot, remember that catalogue components are exempt from style rules (use any of them, never filter or skip one for its look) while the rules apply only to what you write yourself, and meet its budget of at least 15 catalogue components, including a texture, shader, glass or 3D background, a hero, two or more text effects, an image treatment, a cursor or hover piece, animated cards, a marquee where it fits, and an interactive nav or button.

1. If the user did not say what the page is for and the project does not make it obvious, ask one short question first.
2. Look at how real sites differ with `search_references` (the project's category, a neighbour, and a seeded unfiltered search; 15 or more results), settle headline voice, weight, size, alignment, theme, density, radius and medium on purpose, and move at least four away from your last build and from the survey's most common answer. Then choose the fonts yourself (browse with `search_fonts`), as in `use-allui` (never the default pile, never one thick bold sans; try a newspaper serif, a script accent, a quirky grotesk), and take the colours from the project's brand. Then call `page_kit` with the subject and mood as `style`, then scavenge: at least five more searches and compact browsing of whole categories, so you have looked at 60 or more candidates.
3. Pick per slot and call `get_component` for every pick in parallel. Never hand-draw substitutes. Set each one in the page's own colours and fonts so the page flows as one piece, with one background behind everything.
4. Assemble the page in the user's stack: replace sample copy, logos and imagery with real content taken from the project, write the words as in `use-allui`, keep every licence notice, art-direct it, and scrub the tells.
5. Build it from scratch (replace the existing page; do not patch it, unless the user said to keep it). If an allui page already exists, this is a new design, never "already built". Install dependencies, build, run, and look at screenshots at desktop and 390px width, light and dark. Fix what is broken, then do the final review the stop hook asks for.
6. End with the components used (name and page link) and any slot you filled yourself.
