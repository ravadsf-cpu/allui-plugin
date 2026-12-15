---
name: build-page
description: Build a complete, animation-rich landing page or website from the allui component catalogue. Use when the user runs /allui:build-page or asks for a full page or site.
argument-hint: "[what the page is for, e.g. landing page for a coffee roaster]"
---

# Build a full page from allui components

The user wants: $ARGUMENTS

Follow the `use-allui` skill completely, including its component budget (at least 10 catalogue components, with a signature background, a hero, at least two text effects, a cursor or hover piece, animated cards or a bento grid, a marquee where it fits, and an interactive nav or button) and its list of tells to scrub.

1. If the user did not say what the page is for, ask one short question first.
2. Say the sections in one line, then call `page_kit` with the subject and mood as `style`.
3. Pick per slot, then call `get_component` for every pick in parallel.
4. Assemble the page in the user's stack. Replace sample copy, logos and imagery with real content for the subject, and keep every licence notice.
5. Install dependencies, build, run, and look at the page at desktop and 390px width. Fix what is broken.
6. End with the components used (name and page link) and any slot you filled yourself.
