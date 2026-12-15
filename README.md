# allui plugin for Claude

Gives Claude access to every component in the [allui](https://allui.vercel.app) catalogue and tells it to build
UI and landing pages from them, keeping each component's licence credit.

## Install (Claude Code)

```
/plugin marketplace add ravadsf-cpu/allui-plugin
/plugin install allui@allui-plugins
```

or from a terminal:

```
claude plugin install allui --marketplace ravadsf-cpu/allui-plugin
```

## What you get

- The `allui` connector (a remote MCP server at `https://allui.vercel.app/mcp`): `page_kit`, `search_components`, `get_component`, `list_categories`.
- A skill, `use-allui`, that Claude loads on its own for any UI request.
- `/allui:build-page <what the page is for>`: assembles a whole animation-rich page from at least 10 catalogue components.
- `/allui:upgrade-page <page or folder>`: upgrades an existing page with catalogue backgrounds, text effects, heroes and animated cards, and removes generic styling.
- A hook that adds the allui rules (component budget, anti-tell checklist, verify step) whenever a prompt looks like a UI request.

## Connector only (Claude.ai and the desktop app)

Add `https://allui.vercel.app/mcp` as a custom connector at claude.ai/customize/connectors. No sign-in is needed.
