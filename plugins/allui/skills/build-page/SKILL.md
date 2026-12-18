---
name: build-page
description: Build a complete, art-directed landing page or website from the allui component catalogue. Use when the user runs /allui:build-page or asks for a full page or site.
argument-hint: "[what the page is for, e.g. landing page for a coffee roaster]"
---

# Build a full page from allui components

The user wants: $ARGUMENTS

Follow the `use-allui` skill completely: break your autopilot, remember that catalogue components are exempt from style rules (use any of them, never filter or skip one for its look) while the rules apply only to what you write yourself, and hold the page to its bar (show the product in every section, one system, an effects budget, seven to nine sections in a story, nothing colliding, the squint test) using 6 to 12 catalogue pieces that each have a job.

1. If the user did not say what the page is for and the project does not make it obvious, ask one short question first.
2. Look at how real sites differ with `search_references` (the project's category, a neighbour, and a seeded unfiltered search; 15 or more results), settle headline voice, weight, size, alignment, theme, density, radius and medium on purpose, and move at least four away from your last build and from the survey's most common answer. Then choose the fonts yourself (browse with `search_fonts`), as in `use-allui` (never the default pile, never one thick bold sans; the class comes from the subject, and most product sites are a sans with real character), and take the ground and accent from the subject and the starting draw `page_kit` gives you, not from the cream-and-terracotta reflex. Pick the closest page blueprint from `use-allui` and say in one line what the real product looks like on screen. Decide the audience (b2b or b2c, as in `use-allui`): a b2c page also gets the engagement layer. Then call `page_kit` with the subject and mood as `style` and the `audience`, then scavenge for the jobs the page has: more searches and compact browsing of whole categories, so you have looked at 40 or more candidates.
3. Pick for jobs, not slots, and call `get_component` for every pick in parallel. Never hand-draw substitutes. Re-skin each one to the page's colours and fonts so it is one system, with one background treatment and no stacked textures.
4. Assemble the page in the user's stack: replace sample copy, logos and imagery with real content taken from the project, write the words as in `use-allui`, keep every licence notice, and scrub the tells. The hero and every chapter show the real product, large and legible.
5. Build it from scratch (replace the existing page; do not patch it, unless the user said to keep it). If an allui page already exists, this is a new design, never "already built". Install dependencies, build, run, and look at screenshots at desktop and 390px width, light and dark, and one full-page screenshot at a quarter of its size for the squint test. Fix what is broken, then do the final review the stop hook asks for.
6. With the app running, measure it: `node "${CLAUDE_PLUGIN_ROOT}/scripts/check-page.mjs" http://localhost:PORT --audience b2b-or-b2c --surface landing-or-app`, without piping the output. Fix every FAIL, rebuild and run it again until it prints PASS, then look at the screenshots it lists. A hook will not let you finish a page until it has passed.
7. End with the components used (name and page link) and any slot you filled yourself.
