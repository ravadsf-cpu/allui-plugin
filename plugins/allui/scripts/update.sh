#!/usr/bin/env bash
# Moves this plugin to its newest version. Run only when the user has said yes.
#   bash update.sh        update it
#   bash update.sh no     they said no: this version is not mentioned again
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/hooks/guide.sh"; . "$root/hooks/news.sh"
rm -f "$guide/.version" "$guide/.version-failed"
new="$(newest)"; have="$(installed)"
if [ "$1" = no ]; then [ -n "$new" ] && decline "$new"; echo "Noted. allui $new is not mentioned again. Saying \"update allui\" updates it any time."; exit 0; fi
by_hand() { printf '%s Give the user these three lines to paste in a terminal, then carry on:\n%s\n' "$1" "$UPDATE_LINES"; exit 1; }
[ -n "$new" ] || by_hand "allui's server did not say what the newest version is."
later "$new" "$have" || { echo "allui $have is the newest version. There is nothing to update."; exit 0; }
command -v claude >/dev/null 2>&1 || by_hand "The claude command cannot be run from here."
listed() { claude plugin list 2>/dev/null </dev/null | grep -A3 -E '(^|[^a-z-])allui@allui-plugins' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1; }
said="$(claude plugin marketplace update allui-plugins 2>&1 </dev/null && claude plugin update allui@allui-plugins 2>&1 </dev/null)"
now="$(listed)"
if [ -n "$now" ] && ! later "$new" "$now"; then
  echo "allui is now $now. It starts with the user's next Claude Code session, and this one goes on with $have. Tell them that in one line, and carry on with what they asked for."
  exit 0
fi
by_hand "The update did not go through${said:+ ($(printf '%s' "$said" | tail -1 | cut -c1-160))}."
