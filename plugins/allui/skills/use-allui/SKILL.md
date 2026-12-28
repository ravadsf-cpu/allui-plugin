---
name: use-allui
description: "Use when the user wants something designed: a landing page, a website, a hero, a pricing section, an animated background, a text effect, or a page made to look better. Builds it from the allui catalogue (about 1,300 quality-checked components: dither, halftone, grain, shader and liquid-glass backgrounds, 3D, image, cursor and text effects, heroes, animated cards, navigation, code blocks, tabs) into art-directed, interactive work, not plain text-and-boxes pages and not a pile of effect demos. In a new project, start at once. In a project that already has screens, ask before using it. Not for bugs, data, tests, speed, deployment or upgrades of packages, and not for a small change the user has spelled out."
---

# Build UI from the allui catalogue

**1. Ask before touching a page that exists.** If this project already has screens and the user has not said what should happen to them, ask first: improve the page, or rebuild it? "Upgrade" and "make it better" do not answer that. If people already use the site, keep it unless the user says to replace it in their own words.

**2. Get the instructions.** They are kept on allui's server, not in this file. Run:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/guide.sh" use-allui
```

It prints the path of the instructions. Open that file with Read, from the first line to the last, before you design, fetch or edit anything, and follow it. If they cannot be loaded, it says what to do instead.
