#!/usr/bin/env bash
# Two things that are not about one project: whether this plugin has a newer version, and the components
# this person saved on allui. Sourced by lib.sh and by scripts/update.sh.
# Kept outside the plugin's own folder, which is thrown away when the plugin is updated or put back.
keep="${ALLUI_KEEP_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/allui}"
VERSION_URL="${ALLUI_VERSION_URL:-https://allui.vercel.app/plugin/version}"

UPDATE_LINES='claude plugin marketplace remove allui-plugins
claude plugin marketplace add ravadsf-cpu/allui-plugin
claude plugin install allui@allui-plugins'

version_in() { grep -oE '"version" *: *"[0-9]+\.[0-9]+\.[0-9]+"' "$1" 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+'; }
installed() { version_in "$root/.claude-plugin/plugin.json"; }
# Asked for at most four times a day, and not again for ten minutes when nobody answers. Only a number comes
# back, and nothing about the user goes out.
newest() {
  if [ -z "$(find "$guide/.version" -mmin -360 2>/dev/null)" ] && [ -z "$(find "$guide/.version-failed" -mmin -10 2>/dev/null)" ]; then
    mkdir -p "$guide" 2>/dev/null || return 0
    local new="$guide/.version.$$"
    if curl -fsSL -m 3 -o "$new" "$VERSION_URL" 2>/dev/null && [ -n "$(version_in "$new")" ]; then mv -f "$new" "$guide/.version"; rm -f "$guide/.version-failed"
    else rm -f "$new"; : > "$guide/.version-failed"; fi
  fi
  version_in "$guide/.version"
}
# 2.9.0 comes before 2.10.0, so the parts are compared as numbers.
later() { [ "$(printf '%s %s' "$1" "$2" | awk '{ split($1,a,"."); split($2,b,"."); for(i=1;i<=3;i++) { if (a[i]+0 > b[i]+0) { print 1; exit } if (a[i]+0 < b[i]+0) exit } }')" = 1 ]; }
decline() { mkdir -p "$keep" && printf '%s' "$1" > "$keep/update-declined"; }

# The version to tell the user about, or nothing: there is none, they said no to it, or it came up today.
to_tell() {
  local have new; have="$(installed)"; [ -n "$have" ] || return 0
  new="$(newest)"; [ -n "$new" ] && later "$new" "$have" || return 0
  [ "$(cat "$keep/update-declined" 2>/dev/null)" = "$new" ] && return 0
  [ "$(cat "$keep/update-told" 2>/dev/null)" = "$new" ] && [ -n "$(find "$keep/update-told" -mmin -1200 2>/dev/null)" ] && return 0
  mkdir -p "$keep" && printf '%s' "$new" > "$keep/update-told"
  printf '%s' "$new"
}
update_note() {
  local new; new="$(to_tell)"; [ -n "$new" ] || return 0
  cat <<MSG

A NEWER ALLUI IS OUT: $new. This computer has $(installed). Tell the user now, before the work starts, with one more question in AskUserQuestion, beside any other you are asking:
- header "Update", question "allui $new is out and you have $(installed). Update it?", options "Update it for me", "Show me how" and "Not now".
Update it for me: run bash '$root/scripts/update.sh'. Show me how: give them these three lines for a terminal, and say it starts with the next session:
$UPDATE_LINES
Not now: leave it, and do not bring it up again. Whatever they say, carry on with what they asked for. Without that tool, tell them in two lines how to update and that they can ignore it, and carry on without waiting. Never update without a yes.
MSG
}
# What they answered, from the line that holds it. "Not now" is kept, so the same version is never raised again.
UPDATE_ASKED='"allui [0-9]+\.[0-9]+\.[0-9]+ is out[^"]*" *: *"([^"\\]|\\.)*"'
update_answer() {
  local said; said="$(printf '%s' "$1" | grep -oE "$UPDATE_ASKED" | tail -1)"; [ -n "$said" ] || return 0
  if printf '%s' "$said" | sed -E 's/^"[^"]*" *: *//' | grep -qiE '^"(not now|no([^a-z]|$)|skip|never|later)'; then
    decline "$(printf '%s' "$said" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
  fi
}

# The components this person saved. They paste a private address from allui.app/bookmarks once, and it is
# used from then on, in every project on this computer.
SAVED_LINK='https?://(www\.)?allui\.app/saved/[a-z2-7]{20}'
saved_link() { printf '%s' "$1" | grep -oE "$SAVED_LINK" | tail -1; }
keep_saved() { mkdir -p "$keep" && (umask 077; printf '%s' "$1" > "$keep/saved"); }
# What was asked besides the text copied from the bookmarks page.
without_saved() { printf '%s' "$1" | sed -E "s#(These are the components I saved on allui: *)?$SAVED_LINK##g; s#Use the ones that fit when you design pages for me\\.?##g; s#^(\\\\n| )+##; s#(\\\\n| )+\$##"; }
# Fetches the list as it is now. Prints how many there are, "gone" when the address was turned off, or
# nothing when it cannot be read and there is no earlier copy.
saved_count() {
  local link new code; link="$(cat "$keep/saved" 2>/dev/null)"; [ -n "$link" ] || return 0
  mkdir -p "$guide" 2>/dev/null || return 0
  new="$guide/.saved.$$"
  code="$(curl -sSL -m 5 -o "$new" -w '%{http_code}' "${ALLUI_SAVED_URL:-$link}" 2>/dev/null)"
  if head -1 "$new" 2>/dev/null | grep -qE '^[0-9]+ components? saved on allui'; then mv -f "$new" "$guide/saved.txt"
  else rm -f "$new"; [ "$code" = 404 ] && { rm -f "$keep/saved" "$guide/saved.txt"; echo gone; return 0; }; fi
  head -1 "$guide/saved.txt" 2>/dev/null | grep -oE '^[0-9]+'
}
saved_note() {
  local n; n="$(saved_count)"
  case "$n" in
    ''|0) ;;
    gone) printf '\nThe address of the components the user saved on allui no longer works. Tell them in one line that the new one is at https://www.allui.app/bookmarks, and carry on.\n' ;;
    *) printf '\nTHEY SAVED %s ON ALLUI FOR YOU TO BUILD WITH. The list is in %s. Open it with Read before you search. Fetch the ones that have a job here with get_component and prefer them to anything similar. Leave out what does not fit. At the end, say which of their saved pieces you used.\n' "$([ "$n" = 1 ] && echo "ONE COMPONENT" || echo "$n COMPONENTS")" "$guide/saved.txt" ;;
  esac
}
