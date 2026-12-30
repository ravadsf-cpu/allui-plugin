# Made-up sessions and projects for the hook tests. Sourced after setup.sh.
# The instructions live on allui's server. ALLUI_GUIDE_URL=file:///path/to/a/copy tests ones that are not out yet.
export ALLUI_GUIDE_DIR="$T/plugin/guide"; root="$here/plugins/allui"; . "$H/guide.sh"; load_guide || { echo "The instructions could not be loaded from $GUIDE_URL"; exit 1; }
G="$TMPDIR/allui-guard"; n=0
site() { # a project with a real page
  mkdir -p "$1/app"; echo '{}' > "$1/package.json"
  { echo 'export default function Page() {'; echo ' return (<main>'; for i in $(seq 1 40); do echo "    <p className=\"text-lg\">Line $i about the bakery on Mill Lane</p>"; done; echo '</main>)}'; } > "$1/app/page.tsx"; }
begin() { n=$((n+1)); sid="s$n"; proj="$T/$1"; tr="$T/$sid.jsonl"; echo '{"type":"user"}' > "$tr"; }
base() { printf '"session_id":"%s","transcript_path":"%s","cwd":"%s"' "$sid" "$tr" "$proj"; }
say() { printf '{%s,"hook_event_name":"UserPromptSubmit","prompt":"%s"}' "$(base)" "$1" | "$H/remind-allui.sh"; }
edit() { printf '{%s,"hook_event_name":"PreToolUse","tool_name":"Edit","tool_input":{"file_path":"%s/app/page.tsx"}}' "$(base)" "$proj" | "$H/gate-allui.sh"; }
shell() { printf '{%s,"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s","description":"x"}}' "$(base)" "$1" | "$H/gate-allui.sh"; }
fetch() { printf '{%s,"hook_event_name":"PreToolUse","tool_name":"mcp__plugin_allui_allui__get_component","tool_input":{"slug":"x"}}' "$(base)" | "$H/gate-allui.sh"; }
kit() { printf '{%s,"hook_event_name":"PreToolUse","tool_name":"mcp__plugin_allui_allui__page_kit","tool_input":{}}' "$(base)" | "$H/gate-allui.sh"; }
answer() { printf '{%s,"hook_event_name":"PostToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Should I improve the page you have, or rebuild it from scratch?","options":[{"label":"Improve this page"},{"label":"Rebuild from scratch"}]}]},"tool_response":{"questions":[{"options":[{"label":"Improve this page"},{"label":"Rebuild from scratch"}]}],"answers":{"Should I improve the page you have, or rebuild it from scratch?":"%s"}}}' "$(base)" "$1" | "$H/answer-allui.sh"; }
stop() { printf '{%s,"hook_event_name":"Stop"}' "$(base)" | "$H/enforce-allui.sh"; }
log() { printf '%s\n' "$1" >> "$tr"; }
wrote() { log "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"$1\"}]}}"; }
used() { log "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"name\":\"$1\",\"input\":{$2}}]}}"; }
result() { log "{\"type\":\"user\",\"message\":{\"content\":[{\"type\":\"tool_result\",\"content\":\"$1\"}]}}"; }
words() { grep -oE '^Reading check [0-9]+ of [0-9]+: [a-z]+' "$guide/$1.md" | sed 's/.*: //' | tr '\n' ' '; }
mode() { cat "$G/$sid.mode" 2>/dev/null; }
valid() { if printf '%s' "$2" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null; then pass=$((pass+1)); else bad=$((bad+1)); echo "FAIL $1: not JSON: ${2:0:200}"; fi; }

for p in a b c d e f g h i j k l m; do site "$T/$p"; done; mkdir -p "$T/empty"
mkdir -p "$T/starter/app"; echo '{}' > "$T/starter/package.json"; { echo 'export default function Home() { return <main><h1>To get started, edit the page.tsx file.</h1>'; printf ' %.0s' $(seq 300); echo '</main> }'; } > "$T/starter/app/page.tsx"
