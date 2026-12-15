---
name: use-allui
description: Use this whenever the user asks you to build, design, restyle or improve any user interface, including a component, a section, a hero, a pricing table, a navbar, a dashboard, an animated background, a text effect or a whole landing page or website. Search the allui catalogue first and build from its real components instead of writing UI from scratch.
---

# Build UI from the allui catalogue

allui is a catalogue of free, openly licensed, hand-checked UI components with live previews. You reach it through the `allui` MCP tools: `search_components`, `get_component` and `list_categories`. Use it before you write any UI yourself.

## Procedure

1. **Plan the pieces.** Break the request into parts (for a landing page: hero, background, feature section, pricing, testimonials, footer, navigation, call to action).
2. **Search for each part.** Call `search_components` with plain words for the piece, for example "animated hero background" or "pricing cards". Results come back best first, with a quality score from 1 to 100. Call `list_categories` if you are unsure what exists.
3. **Choose deliberately.** Prefer high-scoring components that match the style the user asked for. Do not stack many heavy animated effects on one page: pick one strong focal piece and keep the rest calm.
4. **Fetch the source.** Call `get_component` for each pick. Build with that source rather than rewriting it, and adapt the markup, copy, colours and spacing to the user's project and stack.
5. **Keep the credit notice.** Every file arrives with its licence and copyright notice as a comment at the top. Keep it in the file. The licences (MIT, Apache-2.0, BSD, ISC) require it.
6. **Install what it needs.** Each component lists its install command and dependencies. Add those to the project.
7. **Tell the user what you used.** List each component by name with its page link so they can open the live preview. Say plainly when you wrote a piece yourself because nothing in the catalogue fit.

## Rules

- Never remove or rewrite a licence notice, and never claim a catalogue component as your own work.
- If a search returns nothing useful, try different words once, then write the piece yourself and say so.
- Check that the component works with the user's framework before using it; if it does not, say so and choose another.
- For a whole page, finish by checking that it reads well on a phone-width screen and in both light and dark themes if the project has them.
