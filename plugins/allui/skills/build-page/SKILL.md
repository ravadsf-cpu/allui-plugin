---
name: build-page
description: Build a complete landing page or website section from the allui component catalogue. Use when the user runs /allui:build-page or asks for a full page.
argument-hint: "[what the page is for, e.g. landing page for a coffee roaster]"
---

# Build a page from allui components

The user wants: $ARGUMENTS

Follow the `use-allui` procedure for the whole page:

1. Decide the sections the page needs and say them in one line.
2. Call `page_kit` for those sections. Compare the three candidates for each by name, score and preview link, and pick one. Use `search_components` for anything `page_kit` does not cover.
3. Call `get_component` for every pick, including at least the hero and the background or signature effect. Replace each component's sample copy, logos and imagery with the user's own, and port it to the user's stack if it is not React. Assemble the page in the user's stack, and keep every licence notice.
4. Write real copy for the user's subject, not lorem ipsum or placeholder text, and keep one consistent colour and type scheme across the sections.
5. End with a list of the components used, each with its allui page link, and any section you had to write yourself.

If the user did not say what the page is for, ask one short question first.
