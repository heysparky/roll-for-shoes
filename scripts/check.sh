#!/usr/bin/env bash
# Mechanical checks for the system. Run locally with
#   bash scripts/check.sh
# CI runs the same script on every push and pull request, and nothing deploys
# to the Foundry server unless it passes.
# Needs: bash, git, grep, jq, node (only for the syntax check).
set -uo pipefail
cd "$(dirname "$0")/.."

fail=0
err() { echo "FAIL: $*"; fail=1; }

# Tracked files plus new files not yet committed (ignored files excluded).
files() { git ls-files --cached --others --exclude-standard -- "$@"; }

# --- system.json ------------------------------------------------------------
if ! jq -e 'type == "object"' system.json >/dev/null 2>&1; then
  echo "FAIL: system.json is missing or not valid JSON"; exit 1
fi
# Foundry finds the system by this id, and template paths in the code use it.
jq -e '.id == "roll-for-shoes"' system.json >/dev/null || err 'system.json id must be "roll-for-shoes"'
jq -e '.socket == true' system.json >/dev/null || err 'system.json must declare "socket": true'
version=$(jq -r '.version // ""' system.json)
download=$(jq -r '.download // ""' system.json)
case "$download" in
  */download/"$version"/*|*/download/v"$version"/*) ;;
  *) err "download URL ($download) does not contain version $version" ;;
esac

# Every file system.json loads exists.
while IFS= read -r p; do
  [ -f "$p" ] || err "system.json lists $p, which does not exist"
done < <(jq -r '(.esmodules // [])[], (.scripts // [])[], (.styles // [])[],
                ((.languages // [])[] | .path)' system.json)

# --- JavaScript -------------------------------------------------------------
# Plain `node --check file` can pass a broken ES module, so use stdin instead.
while IFS= read -r f; do
  node --input-type=module --check < "$f" 2>&1 || err "syntax error in $f"
done < <(files '*.js' '*.mjs')

# No bundler, so imports are relative and point at real files.
while IFS=: read -r f line; do
  path=$(sed -E "s/.*(from|import)[[:space:](]*['\"]([^'\"]+)['\"].*/\2/" <<<"$line")
  case "$path" in
    ./*|../*) [ -f "$(dirname "$f")/$path" ] || err "$f imports $path, which does not exist" ;;
    *) err "$f has a non-relative import: $path" ;;
  esac
done < <(files '*.js' '*.mjs' | xargs -r grep -HE "^(import|export|\}).*['\"][^'\"]+['\"];?[[:space:]]*$" \
  | grep -E "(from|import)[[:space:](]*['\"]")

# Every template the code names exists.
while IFS= read -r p; do
  [ -f "${p#systems/roll-for-shoes/}" ] || err "template $p does not exist"
done < <(files '*.mjs' '*.hbs' | xargs -r grep -ohE "systems/roll-for-shoes/[A-Za-z0-9_/.-]+\.hbs" | sort -u)

# --- Strings ----------------------------------------------------------------
# Every literal RFS.* key used in code or templates exists in lang/en.json.
if jq -e 'type == "object"' lang/en.json >/dev/null 2>&1; then
  while IFS= read -r key; do
    jq -e --arg k "$key" 'has($k) or (try getpath($k / ".") catch null) != null' lang/en.json >/dev/null \
      || err "i18n key missing from lang/en.json: $key"
  done < <(files '*.js' '*.mjs' '*.hbs' | xargs -r grep -ohE "['\"\`]RFS\.[A-Za-z0-9_.]*[A-Za-z0-9_]['\"\`]" \
    | tr -d "'\"\`" | sort -u)
else
  err "lang/en.json is not valid JSON"
fi

if [ "$fail" -eq 0 ]; then echo "All checks passed."; fi
exit "$fail"
