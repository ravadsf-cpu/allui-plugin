#!/usr/bin/env bash
# PreToolUse (code edits, shell commands that write code, page_kit and get_component): two things have to happen before Claude may build.
#  1. If a page already exists and the user has not chosen, Claude asks first. Stopped once.
#  2. Claude shows it read the rules to the end, by writing the word from every reading check. Stopped
#     twice at most. Every 25 code edits after that it has to open the rules again, because a long build
#     drifts and older context gets summarised away.
# Every stop is counted, so it can never lock a session.
#  In a finished project allui's own tools wait for a yes as well, however Claude came to reach for them.
#  3. Stopping every Node or Next.js server on the machine is refused: the user may have other projects running.
input="$(cat)"
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/rules.sh"
sid="$(field session_id)"; mode="$(get mode)"
[ -n "$sid" ] || exit 0
transcript="$(field transcript_path)"; cwd="$(field cwd)"
[ -r "$transcript" ] || exit 0
is_allui "$cwd" && exit 0
tool="$(field tool_name)"
deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$(printf '%s\n' "$1" | json | sed 's/\\n$//')"
  exit 0
}
# what allui is being reached for: a whole page, one piece, or nothing of allui's
reach=""
case "$tool" in
  Skill) case "$(field skill)" in allui:*|use-allui|build-page|upgrade-page) reach=page ;; *) exit 0 ;; esac ;;
  *__page_kit) reach=page ;; *allui*get_component) reach=piece ;;
esac
case "$mode" in
  ask|improve|rebuild|new) ;;
  help) [ "$reach" = page ] && [ "$tool" != Skill ] && [ ! -e "$dir/$sid.kit" ] && { put kit 1; deny "page_kit designs a whole new site, and the user asked for one thing in the site they have. Use search_components and get_component, in the site's own look."; }
    exit 0 ;;
  small) exit 0 ;;
  *)
    [ -n "$reach" ] || exit 0
    settle "$cwd"; [ "$(get mode)" = help ] && exit 0
    [ -e "$dir/$sid.declined" ] && deny "The user said they would rather not use allui for this. Build it the normal way."
    is_off "$cwd" && deny "The user turned allui off in this project. Build it the normal way. Saying \"allui on\" brings it back."
    page="$(screens "$cwd")"
    # nothing here yet, so there is nothing to ask about: the build starts, and its checks with it
    if [ -z "$page" ]; then [ "$reach" = page ] && { put from "$(num "$(wc -l < "$transcript" | tr -d ' ')")"; start_mode new "$cwd"; }; exit 0; fi
    [ -e "$dir/$sid.asked" ] && exit 0
    if [ "$reach" = page ]; then start_mode ask "$cwd"; put asked 1; deny "$(ask_first "$page" "$cwd")"; fi
    start_mode offer "$cwd"; put asked 1; deny "$(offer_help "$page")" ;;
esac
[ "$tool" = Skill ] && [ "$mode" != ask ] && exit 0
if [ "$tool" = Bash ] && field command | sed 's/\\n/;/g' | grep -oE '(pkill|killall)[^;&|]*' | grep -E '\b(node|next|next-server|vite|npm|npx|pnpm|bun|astro)\b' | grep -qvE '[0-9]{4}'; then
  deny "That would stop every matching server on this machine, including the user's other projects. Stop only the one you started, by its port: kill \$(lsof -ti tcp:PORT -sTCP:LISTEN)"
fi
case "$tool" in
  Skill|*page_kit|*get_component) ;;
  Bash) field command | grep -qE "$SHELL_WRITE" || exit 0 ;;
  *) case "$(field file_path)" in *.tsx|*.jsx|*.ts|*.js|*.mjs|*.css|*.scss|*.html|*.vue|*.svelte|*.astro|*.mdx) ;; *) exit 0 ;; esac ;;
esac
# several calls sent together are one attempt, not several
strike() { local now; now="$(date +%s)"; [ $((now - $(num "$(get deniedat)"))) -ge 5 ] && put denied $((denied + 1)); put deniedat "$now"; }

settle "$cwd"; mode="$(get mode)"
if [ "$mode" = ask ]; then
  [ -e "$dir/$sid.asked" ] && exit 0
  put asked 1
  deny "$(ask_first "$(screens "$cwd")" "$cwd")
If they have already answered, or this is only a change to one part they named, or a further page beside the others, run this again and it will go through."
fi
[ "$tool" = Skill ] && exit 0
case "$tool" in *page_kit) exit 0 ;; esac

file="$(rules_file)"
denied="$(num "$(get denied)")"
line="$(wc -l < "$transcript" | tr -d ' ')"
if [ ! -e "$dir/$sid.read" ]; then
  set -- $(unread)
  if [ "$1" -ge "$2" ] || [ "$denied" -ge 2 ]; then
    [ "$1" -ge "$2" ] && put read 1 || put read skipped
    put denied 0; put again "$line"
  else
    strike
    deny "Read the whole rules before you build. You have handed in $1 of the $2 reading checks. Open $file with Read, from the first line to the last (every page of it, if it comes in pages). Each part ends in a numbered reading check with a word. Then hand in all $2 by running: $(handin). Then run this again."
  fi
  exit 0
fi
case "$tool" in *get_component) exit 0 ;; esac
edits=$(( $(num "$(get edits)") + 1 )); put edits "$edits"
if [ "$edits" -ge 25 ]; then
  if [ "$denied" -ge 2 ] || reread "$(num "$(get again)")"; then
    put edits 0; put denied 0; put again "$line"
  else
    strike
    deny "A check in the middle of the build. You have made 25 edits since you last read the rules. Open $file with Read, from the first line to the last, compare it with what is built so far, say in two or three lines what you had let slip, and fix that. Then run this edit again."
  fi
fi
exit 0
