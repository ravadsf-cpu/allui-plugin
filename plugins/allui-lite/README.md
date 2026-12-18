# allui lite

Gives Claude access to the [allui](https://allui.vercel.app) component library, and nothing else.

- The same six tools as the full plugin: `search_components`, `get_component`, `page_kit`, `list_categories`, `search_fonts` and `search_references`.
- No rules about how a page should look, how much it says or how it is built.
- No hooks, no skills, no checks when Claude finishes.
- Claude is asked to keep each component's licence and credit notice, because the licences require it.

Install one of the two plugins, not both: `allui` (the full version, which also tells Claude how to build rich, animated, low-text pages) or `allui-lite` (this one).

```
claude plugin marketplace add ravadsf-cpu/allui-plugin
claude plugin install allui-lite@allui-plugins
```
