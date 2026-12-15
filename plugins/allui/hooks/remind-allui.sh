#!/usr/bin/env bash
# When a prompt looks like a UI request, add the allui rules to Claude's context. Plain stdout from a
# UserPromptSubmit hook is added as context. Silent for everything else.
input="$(cat)"
if printf '%s' "$input" | grep -qiE 'landing ?page|web ?site|home ?page|\bsite\b|hero|navbar|nav ?bar|pricing|dashboard|ui component|user interface|animated|animation|background|\bUI\b|\bcomponents?\b|section|footer|testimonial|redesign|restyle|make .* (look|cool|better)|frontend|front-end|landing'; then
  cat <<'MSG'
allui rules for this UI task: the user wants an ambitious, animation-rich, interactive result built heavily from the allui catalogue.
- Call page_kit first (pass the subject and mood as style), then get_component for every pick. Use at least 10 catalogue components for a page; there is no upper limit, so use as many as make it better.
- Always include: a signature animated background or 3D scene, a hero, at least two text effects, a cursor or hover-reactive piece, animated cards or a bento grid, and a marquee where it fits.
- Do not write these pieces from scratch. Adapt the catalogue source: replace sample copy and logos with the user's own, keep every licence notice.
- Scrub: no small all-caps tracked labels above titles, no purple gradients or gradient text, no glow orbs, no pulsing dots, no invented stats or fake logos, no emoji icons, no em dashes.
- Build, run and look at it at desktop and 390px width before you say it is done. List the components you used with their links.
MSG
fi
exit 0
