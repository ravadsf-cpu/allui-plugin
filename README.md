# allui plugin for Claude

Gives Claude access to every component in the [allui](https://www.allui.app) catalogue and tells it to build
UI and landing pages from them, keeping each component's licence credit.

## Two versions

- **allui** (the full version, the default): the library plus the rules, hooks and checks that make Claude build rich, animated, low-text landing pages and product UI from it.
- **allui-lite**: the library only. The same six tools, with no rules about the look, the words or the build, and no hooks or checks.

Install one of them, not both.

## Install (Claude Code)

Step-by-step instructions, with copy buttons, are at https://www.allui.app/connect.

```
/plugin marketplace add ravadsf-cpu/allui-plugin
/plugin install allui@allui-plugins
```

or from a terminal:

```
claude plugin install allui --marketplace ravadsf-cpu/allui-plugin
```

## What you get

- The `allui` connector (a remote MCP server at `https://www.allui.app/mcp`): `page_kit`, `search_components`, `get_component`, `list_categories`, `search_fonts` (a plain browser over 1,796 open-licence Google Fonts families; Claude chooses and pairs them) and `search_references` (measurements of thousands of real product sites: headline face, weight, size, tracking, alignment, theme, radius, motion; Claude looks at how widely real sites differ in the project's category before it decides, and never copies one).
- A skill, `use-allui`, that Claude loads on its own when something is to be designed.
- **It does as much as you asked for, and asks when it is not sure.** You never have to say "use allui".

  | You say | allui does |
  |---|---|
  | "Fix the login bug", "write tests", "deploy it" | Nothing |
  | "Start the landing page", in a new project | Starts at once |
  | "Add a pricing page", in a finished project | Asks whether it may help, then builds only that, in your site's own look |
  | "Upgrade my website" | Asks: improve this page, or rebuild it from scratch? |
  | The same, on a site people seem to use | Keeps it and improves it. It is rebuilt only if you say so in your own words |

  It takes a site to be in use when the project shows two or more signs: set up for publishing, user accounts, payments, analytics, a long history. It reads file names, dependencies and schemas, never `.env` files, and it cannot see how many people there are. Before any rebuild, the old page is kept on a git branch.
- **It builds with what you saved.** Bookmark components at [allui.app](https://www.allui.app), copy the text on your [bookmarks page](https://www.allui.app/bookmarks) into Claude once, and Claude looks at your list first in every project on that computer. The address is kept in `~/.claude/allui/saved`. "Forget my allui bookmarks" removes it.
- **It tells you when there is a newer version**, once a day at most and only while allui is already at work. Say yes and Claude updates it, ask how and it shows you, or say no and it does not mention that version again. "Update allui" does it at any time.
- **"allui off"** keeps it quiet in a project until you say **"allui on"**.
- `/allui:upgrade-page <page or folder>`: improves an existing page. It keeps the layout, words, fonts and colours, adds components in the three to seven places where they fit (a blank background, a phrase worth highlighting, a button, cards and images that do nothing under the pointer), and polishes.
- `/allui:build-page <what the page is for>`: builds a whole page from the catalogue pieces that have a job on it (usually 4 to 12), on grounds with something in them and never on plain colour.
- Five hooks:
  - One decides how much allui does for a request: nothing, a question, or the rules. Its output stays under 10,000 characters, because Claude Code cuts longer hook output to a preview.
  - One gives Claude the rules for whichever path you picked.
  - One keeps allui's own tools waiting for your yes in a finished project, and during a build stops the first code edit until Claude has shown it read the rules to the end, and sends it back to them every 25 edits. Each stop is counted, so it can never lock a session.
  - One scans every file Claude writes for the usual AI defaults (all-caps labels above titles, glow, gradient text, pulsing dots, default fonts, invented stats, machine-sounding copy), and for things that shut people out or leak (a removed focus ring, blocked zoom, a clickable `div`, a secret key in the source). Catalogue components are exempt. When a file holds a form, an application screen, prices, server code, an email or an AI feature, it points Claude at the instructions for that, once. It speaks up only during something you asked allui to do, and only about lines Claude wrote. Otherwise it keeps a note for the next question.
  - One checks the work when Claude tries to finish. A new page is held to the full rules, and Claude reads them again. An improved page has to be recognisably the same page.
- A render check, `scripts/check-page.mjs`, that a page has to pass before it can be finished. It opens the running page in a real browser at 1440px and 390px, light and dark, and fails on what a person would see: sideways scroll, small text or tap targets, em dashes, placeholders, dead links, broken images or fonts, unreadable text, a missing header, an accent with no job, a page with nothing to look at. Every page also fails if the first screen ignores the pointer, if there are fewer than two things to operate, if scrolling changes nothing, if more than half its screens are mostly blank colour, if fewer than a quarter of them are alive when nobody is touching the page, or if a section is crammed with words. It looks for the small giveaways of generated pages too, about seventy of them: a default tab title, a blank share card, rows of identical icon cards, emoji for icons, stand-in names, fields without labels, no visible focus, stock accent colours, text that vanishes under reduced motion, sideways scroll at any width from 320px to 1920px. Strong ones fail by themselves. Weak ones are warnings until four different ones are on the same page. Put `data-allui-piece="its-slug"` on the outer element of a catalogue component and its style is not judged. A consumer page also needs something big on the first screen and motion on most screens. `--improve` checks a page that was improved: only what is broken fails. `--site` checks every route the header and footer link to. It needs Playwright in the project (`npm i -D playwright && npx playwright install chromium`).

## Where the instructions are

They are kept on allui's server, not in this repository. The plugin fetches them as plain text the first time they are needed and once a day after that, and keeps them in its own `guide` folder. No code is fetched, and nothing about you or your project is sent. The newest version number is looked up the same way, up to four times a day. If the server cannot be reached, Claude says so and works from the connector.

## Updating

From 2.20 on, Claude tells you when there is a newer version, and "update allui" installs it. Claude Code does not update plugins from other marketplaces by itself unless you turn that on (`/plugin`, Marketplaces, allui-plugins). Versions before 2.16 can replace an existing page, and versions before 2.19 cannot update themselves, because this repository was replaced then. These three lines work from any version:

```
claude plugin marketplace remove allui-plugins
claude plugin marketplace add ravadsf-cpu/allui-plugin
claude plugin install allui@allui-plugins
```

## Connector only (Claude.ai and the desktop app)

Add `https://www.allui.app/mcp` as a custom connector at claude.ai/customize/connectors. No sign-in is needed.

## Testing the hooks

`bash tests/hooks.test.sh` runs every hook over made-up sessions: each way of asking, each answer, and each order they can arrive in. `bash tests/news.test.sh` does the same for the update question and saved components. `bash tests/page-check.test.sh` runs the render check on small pages with known faults. `bash tests/tells.test.sh` holds one small page for each giveaway, and a careful page that has none. All four use a temporary folder or none and can run side by side.

## Terms

Free to install and use, on as many projects as you like, paid work included. The plugin and its instructions are not open source: please do not copy, republish or resell them. See `LICENSE`. The components it fetches are other people's work, each under its own open licence, and what you build with them is yours.
