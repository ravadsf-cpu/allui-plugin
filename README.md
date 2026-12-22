# allui plugin for Claude

Gives Claude access to every component in the [allui](https://allui.vercel.app) catalogue and tells it to build
UI and landing pages from them, keeping each component's licence credit.

## Two versions

- **allui** (the full version, the default): the library plus the rules, hooks and checks that make Claude build rich, animated, low-text landing pages and product UI from it.
- **allui-lite**: the library only. The same six tools, with no rules about the look, the words or the build, and no hooks or checks.

Install one of them, not both.

## Install (Claude Code)

Step-by-step instructions, with copy buttons, are at https://allui.vercel.app/connect.

```
/plugin marketplace add ravadsf-cpu/allui-plugin
/plugin install allui@allui-plugins
```

or from a terminal:

```
claude plugin install allui --marketplace ravadsf-cpu/allui-plugin
```

## What you get

- The `allui` connector (a remote MCP server at `https://allui.vercel.app/mcp`): `page_kit`, `search_components`, `get_component`, `list_categories`, `search_fonts` (a plain browser over 1,796 open-licence Google Fonts families; Claude chooses and pairs them) and `search_references` (measurements of thousands of real product sites: headline face, weight, size, tracking, alignment, theme, radius, motion; Claude looks at how widely real sites differ in the project's category before it decides, and never copies one).
- A skill, `use-allui`, that Claude loads on its own for any UI request.
- `/allui:build-page <what the page is for>`: assembles a whole art-directed page from 6 to 12 catalogue pieces that each do a job, held to a quality bar: the real product in every section, one system, an effects budget, a story, nothing colliding.
- `/allui:upgrade-page <page or folder>`: upgrades an existing page with catalogue backgrounds, text effects, heroes and animated cards, and removes generic styling.
- A render check, `scripts/check-page.mjs`, that a hook requires before a page can be finished. It opens the running page in a real browser at 1440px and 390px, light and dark, and prints PASS or FAIL for the things a person would see: sideways scroll on a phone, text under 14px, tap targets under 44px, em dashes, placeholder text, dead links, broken images or fonts, unreadable text and errors in the console; and for a consumer page more than 300 words, a first screen with nothing big on it, a hero that ignores the pointer, no pinned scroll story, and screens without motion. It needs Playwright in the project (`npm i -D playwright && npx playwright install chromium`); the hook says so when it is missing.
- Three hooks. One adds the allui rules whenever a prompt looks like a UI request. For a page or site it also adds the standing orders, so you never have to type them: make it genuinely excellent, build it from scratch, install dependencies, run it, look at it. It holds the page to a quality bar taken from Linear, Vercel, Supabase, Resend, Cursor and Clerk: the subject's real artifact at real scale in every section, one system, an effects budget (6 to 12 catalogue pieces that each have a job, at most three effects, one background treatment), a different composition from section to section, nothing colliding, and a squint test on a full-page screenshot. For consumer and individual audiences (b2c) it adds a required engagement layer on top: a signature object (globe, 3D scene, fluid or particle field) as the first screen's focal visual, a pinned scroll story, content that flows in as you scroll, three things to operate, the accent used at scale, and 300 words of copy or fewer. page_kit lists signature candidates and gives motion recipes, and the hook checks the code for them. B2B pages are unchanged. For a nonprofit, charity, campaign or advocacy page (`cause`) it points the design at the problem instead of adding the consumer engagement layer, without giving the page less design: the problem is the hero and the spectacle, the evidence is made into the art direction, every claim traces to a source named on the page, the ask is reachable from every screen, there are 6 to 10 pieces with at least one a background, scene or image treatment, and motion explains rather than decorates. The measured baseline is forsemus.org. Under all of it sits a floor that no layer can override: a page of headings, body text, rules and form controls on default white is the one outcome these rules exist to prevent, and the render check measures the page's visual world on five axes and fails it at one or fewer. And when the subject has nothing built yet (a new nonprofit, a campaign, a pre-launch idea) every page is told to ask the user what real material exists rather than inventing it: no hand-written SVG standing in for a photograph or an interface, no counters animating numbers that have not happened, and no section filled with an effect because there was nothing to put in it. The render check fails a page that ships a drawn stand-in, and it also asks Claude to open the deployed URL, because a green local build is not a shipped page. And when the subject makes something (hardware, a machine, a board, a building, furniture, a kit, a vehicle, an instrument, a prototype, a device, or software that assembles something), every thing it makes gets its own detailed assembly animation, at any audience, and that animation is the section rather than a decoration in it: the product's real parts, eight or more of them in the order it is really put together, at two thirds of the container with each part named as it lands, scrubbed by scroll or steppable and replayable, 60fps on transform and opacity, and the finished object shown assembled under reduced motion. page_kit returns the layer and a list of assembly candidates whenever the subject is a making or hardware one, and the hook blocks a page about making things that never shows anything being made. It tells Claude that a repeat request for a page means a new design (never "it is already built"), to look at how real sites differ with `search_references` and settle headline voice, weight, size, alignment, theme, density, radius and medium on purpose (moving at least four away from its last build and from the most common answer), and to choose distinctive fonts itself (never the default pile or one thick bold sans; the class comes from the subject), to start from a real site drawn by seed (headline kind, theme, ground, accent, alignment) and write a short ledger of what it kept and changed and why, to re-skin every component to the page's own system, and to write copy from the project's real facts. One scans every file Claude writes for the things the user does not want in Claude's own code (all-caps eyebrow labels, glow behind letters, glow, bloom, aurora and gradient backgrounds, pulsing dots, invented stats and the other common AI defaults) and reports them at once; catalogue components are exempt. One checks the work when Claude tries to finish: it sends a page back if it used too few components, never looked at real sites, or was never built or looked at, then asks for one final review of fonts, colour, flow and copy. The scanner also flags heavy 800 and 900 headline weights, crushed tracking, headline line-height that makes descenders touch, default fonts and machine-sounding copy.

## Connector only (Claude.ai and the desktop app)

Add `https://allui.vercel.app/mcp` as a custom connector at claude.ai/customize/connectors. No sign-in is needed.
