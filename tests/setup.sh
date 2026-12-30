# Shared by the tests: a temporary folder and the three ways to check something.
here="$(cd "$(dirname "$0")/.." && pwd)"
H="$here/plugins/allui/hooks"
T="$(mktemp -d)/with space"; mkdir -p "$T"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"; export CLAUDE_PLUGIN_DATA="$T/data"
# Nothing here touches what is kept for the person running the tests, or asks the real server for a version.
export ALLUI_KEEP_DIR="$T/keep" ALLUI_VERSION_URL="file://${T// /%20}/version.json"; printf '{"version":"0.0.1"}' > "$T/version.json"
pass=0; bad=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else bad=$((bad+1)); echo "FAIL $1: wanted [$2], got [$3]"; fi; }
has() { case "$2" in *"$3"*) pass=$((pass+1)) ;; *) bad=$((bad+1)); echo "FAIL $1: no \"$3\" in: ${2:0:200}" ;; esac; }
hasnt() { case "$2" in *"$3"*) bad=$((bad+1)); echo "FAIL $1: should not say \"$3\"" ;; *) pass=$((pass+1)) ;; esac; }
finish() { echo "$pass passed, $bad failed"; rm -rf "$(dirname "$T")"; [ "$bad" = 0 ]; }
