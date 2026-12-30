#!/usr/bin/env bash
# allui's instructions are not in this repository. They are kept on allui's server and fetched the first
# time they are needed, then once a day, as one text file that is split into parts here. Only text is
# fetched, never code, and nothing about the user or the project is sent.
# Needs $root, the plugin's own folder. A page in progress is never held up by a server that is down:
# with no instructions there is nothing to check a reading of, and the reader is told what to do instead.
guide="${ALLUI_GUIDE_DIR:-$root/guide}"
GUIDE_URL="${ALLUI_GUIDE_URL:-https://allui.vercel.app/plugin/guide}"

load_guide() {
  [ -z "$(find "$guide/.fresh" -mmin -1440 2>/dev/null)" ] || return 0
  # a server that just failed is not asked again for a few minutes
  [ -z "$(find "$guide/.failed" -mmin -3 2>/dev/null)" ] || return 1
  mkdir -p "$guide" 2>/dev/null || return 1
  local new; new="$(mktemp -d "$guide/.new.XXXXXX")" || return 1
  if curl -fsSL -m 8 -o "$new/.all" "$GUIDE_URL" 2>/dev/null && [ "$(tail -n 1 "$new/.all")" = "=== end" ]; then
    # "=== name" starts a part. A name is letters, digits and dashes, so a part can only ever land in this folder.
    awk -v to="$new" '/^=== [a-z0-9-]+\.(md|txt)$/ { out = to "/" $2; next } /^=== end$/ { out = "" } out { print > out }' "$new/.all"
    local f; for f in "$new"/*.md; do [ -e "$f" ] || continue; swap "$(cat "$f")" '{{root}}' "$root" > "$new/.md" && echo >> "$new/.md" && mv -f "$new/.md" "$f"; done
    mv -f "$new"/* "$guide/" 2>/dev/null && : > "$guide/.fresh" && rm -f "$guide/.failed"
  else : > "$guide/.failed"; fi
  rm -rf "$new"
  [ -e "$guide/.fresh" ]
}

swap() { # text, mark, words: every mark replaced, whatever characters the words hold
  local t="$1" done=""
  while :; do case "$t" in *"$2"*) done="$done${t%%"$2"*}$3"; t="${t#*"$2"}" ;; *) break ;; esac; done
  printf '%s' "$done$t"
}

NO_GUIDE="allui's instructions could not be loaded: its server did not answer. Tell the user so in one line. If a page already exists and they have not said to replace it, keep it and improve it. Work from the connector (page_kit for a new page, then search_components and get_component), look at the result at 1440px and 390px, and try again later with: bash '$root/scripts/guide.sh'"

# Prints one part of the instructions, with this machine's paths filled in.
tell() { # part
  load_guide
  [ -s "$guide/$1.txt" ] || { printf '%s\n' "$NO_GUIDE"; return; }
  # a line for plugins from before 2.20, which could not look for a newer version themselves
  local t; t="$(grep -v '^Older plugin: ' "$guide/$1.txt")"
  t="$(swap "$t" '{{rules}}' "$(rules_file)")"; t="$(swap "$t" '{{handin}}' "$(handin)")"
  t="$(swap "$t" '{{draw}}' "${drawtext:-}")"; swap "$t" '{{root}}' "$root"; echo
}
