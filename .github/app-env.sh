#!/usr/bin/env bash
# The Publish apps workflow's facts for one app (APP-1), written to $GITHUB_ENV: DIR (its R2 folder) and NOTE (its
# latest.json URL). Without a build number it also reads the published note: BUILD = its build + 1 (at least 2,
# above pubspec's +1) and VERSION = pubspec's major.minor + BUILD, printed as "build version" for the plan job.
set -euo pipefail
app=$1
base=${UPDATE_BASE_URL%/}
[ -n "$base" ] || { echo "UPDATE_BASE_URL secret missing" >&2; exit 1; }
if [ "$app" = shelf ]; then dir=shelf; else
  [ -n "${ONBOARD_DIR:-}" ] || { echo "ONBOARD_DIR secret missing" >&2; exit 1; }
  dir=$ONBOARD_DIR
fi
note="$base/apps/$dir/latest.json"
if [ -n "${GITHUB_ENV:-}" ]; then { echo "DIR=$dir"; echo "NOTE=$note"; } >> "$GITHUB_ENV"; fi
[ $# -ge 2 ] && exit 0
code=$(curl -s -o note.json -w '%{http_code}' "$note?nocache=$(date +%s)")
case $code in
  200) last=$(python3 -c 'import json;print(int(json.load(open("note.json"))["build"]))') ;;
  404|403) last=1 ;;
  *) echo "can't read $app's note (HTTP $code)" >&2; exit 1 ;;
esac
rm -f note.json
build=$((last + 1))
mm=$(sed -n 's/^version: *\([0-9]*\.[0-9]*\)\..*/\1/p' pubspec.yaml)
echo "$build $mm.$build"
