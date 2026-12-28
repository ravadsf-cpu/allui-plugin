---
name: build-page
description: Build a complete, art-directed landing page or website from the allui component catalogue. Use when the user runs /allui:build-page, or asks for a full page or site in a project that has none yet. In a project that already has screens, ask first.
argument-hint: "[what the page is for, e.g. landing page for a coffee roaster]"
---

# Build a full page from allui components

The user wants: $ARGUMENTS

**1. Ask before touching a page that exists.** If this project already has screens and the user has not said what should happen to them, ask first: improve the page, or rebuild it? "Upgrade" and "make it better" do not answer that. If people already use the site, keep it unless the user says to replace it in their own words.

**2. Get the instructions.** They are kept on allui's server, not in this file. Run:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/guide.sh" build-page
```

It prints the path of the instructions. Open that file with Read, from the first line to the last, before you design, fetch or edit anything, and follow it. If they cannot be loaded, it says what to do instead.
