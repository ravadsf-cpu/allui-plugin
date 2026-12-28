---
name: upgrade-page
description: "Improve a page or site that already exists without rebuilding it: keep its layout, words, fonts and colours, and add allui components where they fit (a blank background, a phrase worth highlighting, a button, a card, an image), then polish. Use when the user runs /allui:upgrade-page or asks for an existing page to look better. Not for upgrading packages, speed or bugs."
argument-hint: "[which page or folder to improve, and the feel you want]"
---

# Improve an existing page with allui

Target: $ARGUMENTS

**1. Ask before touching a page that exists.** If this project already has screens and the user has not said what should happen to them, ask first: improve the page, or rebuild it? "Upgrade" and "make it better" do not answer that. If people already use the site, keep it unless the user says to replace it in their own words.

**2. Get the instructions.** They are kept on allui's server, not in this file. Run:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/guide.sh" upgrade-page
```

It prints the path of the instructions. Open that file with Read, from the first line to the last, before you design, fetch or edit anything, and follow it. If they cannot be loaded, it says what to do instead.
