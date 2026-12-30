#!/usr/bin/env bash
# The words the hooks hand to Claude. Each function prints one message. The questions are written here;
# the instructions themselves are kept on allui's server and printed with "tell" (see guide.sh).

seen_so_far() { local w; w="$(noticed)"; [ -z "$w" ] || echo "allui's file check has noticed these on the way, and left them alone: $w. Mention them in the question if they matter to it. Change them only if the answer is yes."; }

ask_first() { # page, cwd
  local live; live="$(people "$2")"
  if [ -n "$live" ]; then cat <<MSG
ASK FIRST, AND KEEP THE PAGE. This project is finished ($1) and people probably use it: $live. Such a site is never replaced unless the user says so in their own words. Before you design, fetch or edit anything, ask one question with the AskUserQuestion tool:
- header: "Approach"
- question: "People may already use this site, so I will keep it and improve it. How much should I touch?" Name the signs in a few words.
- option "Improve this page": keeps your layout, words, fonts and colours. Adds components where they fit and polishes.
- option "Only one part of it": you say which part, and nothing else changes.
Use those labels exactly, do not offer a rebuild as an option, and say in the text that they can type "rebuild from scratch" if they do want it replaced.
MSG
  else cat <<MSG
ASK FIRST. This project already has a page ($1), and the user has not said what should happen to it. Before you design, fetch or edit anything, ask one question with the AskUserQuestion tool:
- header: "Approach"
- question: "Should I improve the page you have, or rebuild it from scratch?"
- option "Improve this page": keeps your layout, words, fonts and colours. Adds components where they fit and polishes.
- option "Rebuild from scratch": a new design replaces it.
Use those two labels exactly.
MSG
  fi
  cat <<'MSG'
If more than one page could be meant, ask which in the same go, and work on that one only. The user can also type something else, and then you do exactly that. Without that tool, ask in one plain sentence, then stop and wait. Words like "upgrade", "improve", "better" or "redesign" do not answer it: someone said "upgrade" and lost a page they liked. Asking costs a second and a wrong guess costs the page, so when in doubt, ask.
Judge the request by what it means. If it is not about how the site looks (speed, data, a bug, a dependency), none of this applies: do what was asked and do not mention allui.
If they answer improve, load the allui:upgrade-page skill, read it to the end and follow it. If they answer rebuild, load the allui:use-allui skill, read it to the end and follow it.
MSG
  seen_so_far
}

offer_help() { # page
  cat <<MSG
This project is finished ($1), and the request reads as something new or restyled in it. Before you design it, ask one question with the AskUserQuestion tool:
- header: "allui"
- question: "Want allui to help design this?" Name the page or section in it.
- option "Yes, use allui": it matches your site's own look, with components from allui where they fit.
- option "No, keep it plain": built the normal way.
- option "Never in this project": allui stays quiet here until you say "allui on".
Use those labels exactly. Without that tool, ask in one plain sentence, then stop and wait. Whatever the answer, only the thing they asked for changes.
If the request is not about how anything looks, or they spelled out exactly what they want, do not ask: do that, and do not mention allui.
MSG
  seen_so_far
}

if_it_is_the_look() { # page, cwd
  local live; live="$(people "$2")"
  cat <<MSG
Only you can tell what this request is about. If it is not about how the site looks, ignore this note, do what was asked and do not mention allui.
If it is, this project is finished ($1)${live:+ and people probably use it ($live)}, so before you design, fetch or edit anything ask with AskUserQuestion, header "Approach": "Should I improve the page you have, or rebuild it from scratch?", with the options "Improve this page" and "Rebuild from scratch"${live:+ (leave that second option out here, and offer \"Only one part of it\" instead: a site people use is replaced only when the user says so in their own words)}. Then follow the answer.
MSG
}

answered() { # yes, no or never
  case "$1" in
    no) echo "They would rather not use allui for this. Build it the normal way, in the site's own style, and do not bring allui up again for this request." ;;
    never) echo "allui is now off in this project. Build it the normal way. Tell the user in one line that \"allui on\" brings it back." ;;
    yes) tell help; saved_note ;;
  esac
}

chosen() { # rebuild or improve, cwd
  if [ "$1" = rebuild ]; then
    local old; old="$(keep_old "$2")"
    if [ -n "$old" ]; then echo "The page as it was, unsaved changes included, is kept on the git branch $old. Tell the user that name before you start and again at the end: \"git checkout $old -- .\" brings it back. Rebuild only the page they mean and leave the rest of the site working: its other pages, its sign-in, its data and its links."
    else echo "This project has no git history to go back to. Before you change anything, copy the files you will replace to a folder outside the source and tell the user where. Rebuild only the page they mean and leave the rest of the site working: its other pages, its sign-in, its data and its links."; fi
    echo "The user chose to rebuild from scratch. The new design replaces the old page and must be clearly different from it: new type, theme, layout and motif."
    page_rules
  else tell improve; saved_note; fi
}

page_rules() { tell page; saved_note; }

piece_rules() { tell piece; saved_note; }
