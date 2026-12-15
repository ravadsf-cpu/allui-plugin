#!/usr/bin/env bash
# Adds a one-line reminder when the prompt looks like a UI request. Plain stdout from a
# UserPromptSubmit hook is added to Claude's context. Silent for everything else.
input="$(cat)"
if printf '%s' "$input" | grep -qiE 'landing ?page|web ?site|homepage|hero|navbar|pricing|dashboard|ui component|user interface|animated background|\bUI\b|\bcomponent\b|section|footer|testimonial|redesign|restyle'; then
  echo "allui reminder: this looks like a UI request. Search the allui catalogue first (search_components, then get_component), build from those components, and keep their licence notices."
fi
exit 0
