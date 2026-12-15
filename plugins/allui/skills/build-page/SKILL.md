---
name: build-page
description: Build a complete, art-directed, animation-rich landing page or website from the allui component catalogue. Use when the user runs /allui:build-page or asks for a full page or site.
argument-hint: "[what the page is for, e.g. landing page for a coffee roaster]"
---

# Build a full page from allui components

The user wants: $ARGUMENTS

Follow the `use-allui` skill completely: break your autopilot, remember that catalogue components are exempt from style rules (use any of them, never filter or skip one for its look) while the rules apply only to what you write yourself, and meet its budget of at least 15 catalogue components, including a texture, shader, glass or 3D background, a hero, two or more text effects, an image treatment, a cursor or hover piece, animated cards, a marquee where it fits, and an interactive nav or button.

1. If the user did not say what the page is for and the project does not make it obvious, ask one short question first.
2. Call `page_kit` with the subject and mood as `style`, then scavenge: at least five more searches and compact browsing of whole categories, so you have looked at 60 or more candidates.
3. Pick per slot and call `get_component` for every pick in parallel. Never hand-draw substitutes.
4. Assemble the page in the user's stack: replace sample copy, logos and imagery with real content, keep every licence notice, art-direct it, and scrub the tells.
5. Install dependencies, build, run, and look at the page at desktop and 390px width. Fix what is broken.
6. End with the components used (name and page link) and any slot you filled yourself.
