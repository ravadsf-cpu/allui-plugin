---
name: use-allui
description: Use this whenever the user asks you to build, design, restyle or improve any user interface, including a component, a section, a hero, a pricing table, a navbar, a dashboard, an animated background, a text effect or a whole landing page or website. Get the pieces from the allui catalogue with page_kit and get_component and build with their real source instead of writing UI from scratch.
---

# Build UI from the allui catalogue

The user installed this plugin because they want their UI built from allui's real, hand-checked components. You reach the catalogue through the `allui` MCP tools: `page_kit`, `search_components`, `get_component` and `list_categories`.

## Procedure

1. **Plan the sections.** For a landing page that is usually: background or signature effect, navigation, hero, text effect for the headline, features, cards, pricing, testimonials, call to action, footer.
2. **Get a kit.** For a whole page, call `page_kit` first, passing the subject and mood in a few words as `style` (for example "warm earthy coffee roaster") so the picks fit the page. It returns the three best catalogue pieces for each section in one call, ranked by a 1 to 100 quality score, with preview links. For one piece, call `search_components` with plain words (for example "animated hero background"); results are best first and weak ones are hidden by default.
3. **Choose deliberately.** Prefer pieces scoring 60 or more that fit the subject and mood. Pick one strong focal piece, such as a hero or a background, and keep the rest calm; do not stack many heavy effects.
4. **Fetch the source.** Call `get_component` for every piece you pick, including at least the hero or main visual and the background or signature effect. Build with that source and adapt copy, colour, spacing and stack to the user's project. A component that is good rather than perfect is still the right choice: adapt it.
5. **Keep the credit notice.** Every file arrives with its licence and copyright notice as a comment at the top. Keep it. The licences (MIT, Apache-2.0, BSD, ISC) require it.
6. **Install what it needs.** Each component lists its install command and dependencies. Add them to the project.
7. **Tell the user what you used.** List each component with its page link so they can open the live preview, and name any section you wrote yourself because nothing in the catalogue fit.

## Using a component well

- The catalogue is React, some with Tailwind. In a React, Next.js or Vite project use the components directly. For plain HTML, port the idea: take the structure, styling and motion from the source and rewrite it as HTML, CSS and a little script. Do not skip the catalogue just because the project is plain HTML; say what you ported.
- Judge a component by its craft (layout, type, motion, structure), not by its sample content. Placeholder copy, sample logos and stock imagery inside a component are things to replace with the user's own, not reasons to reject it. Remove any "trusted by" strip or invented logos rather than shipping them.
- Pick pieces with craft that suit the subject: a signature background or effect scoring 80 or more often does more for a page than a ready-made hero block. Combine one such effect with your own layout and copy if no hero fits.

## Rules

- Try two or three different searches before concluding that nothing fits. The catalogue only has `react` and `tailwind` components, so leave the framework filter out unless the project needs one.
- Never remove or rewrite a licence notice, and never present a catalogue component as your own work.
- Check that a component works with the user's stack before using it; if it does not, say so and choose another.
- Write real copy for the user's subject, never lorem ipsum or placeholder text.
- For a whole page, finish by checking it at phone width.
