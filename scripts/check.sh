#!/usr/bin/env bash
# Mechanical checks for a Foundry VTT module or system. Run locally with
#   bash scripts/check.sh
# CI runs the same script on every push and pull request, and nothing deploys
# to the Foundry server unless it passes.
# Needs: bash, git, grep, awk, jq, node (only for the syntax check).
#
# Everything above "This repo's own checks" is the same file in every Foundry
# repo. Change it in the knowledgebase's new-module kit first, then copy it to
# each repo.
set -uo pipefail
cd "$(dirname "$0")/.."

fail=0
err() { echo "FAIL: $*"; fail=1; }

# Tracked files plus new files not yet committed (ignored files excluded).
files() { git ls-files --cached --others --exclude-standard -- "$@"; }

# --- module.json or system.json ---------------------------------------------
if [ -f module.json ] && [ -f system.json ]; then
  echo "FAIL: found both module.json and system.json; keep one"; exit 1
elif [ -f system.json ]; then kind=system
else kind=module
fi
manifest=$kind.json
if ! jq -e 'type == "object"' "$manifest" >/dev/null 2>&1; then
  echo "FAIL: $manifest is missing or not valid JSON"; exit 1
fi
for field in id title version compatibility download; do
  jq -e --arg f "$field" 'has($f)' "$manifest" >/dev/null || err "$manifest has no \"$field\""
done
id=$(jq -r '.id // ""' "$manifest")
version=$(jq -r '.version // ""' "$manifest")
download=$(jq -r '.download // ""' "$manifest")
case "$id" in *[!a-z0-9-]*|"") err "id \"$id\" should be lowercase letters, digits and hyphens";; esac
case "$version" in v*) err "version must not start with v ($version)";; esac

# The download URL names the current version, so updates fetch the right zip.
case "$download" in
  */download/"$version"/"$kind".zip) ;;
  *) err "download URL ($download) should end in /download/$version/$kind.zip" ;;
esac

# Every file the manifest lists exists.
while IFS= read -r p; do
  [ -e "$p" ] || err "$manifest lists $p, which does not exist"
done < <(jq -r '(.esmodules // [])[], (.scripts // [])[], (.styles // [])[],
                ((.languages // [])[] | .path), ((.packs // [])[] | .path)' "$manifest")

# Without "socket": true the server silently drops every socket message.
if files '*.js' '*.mjs' | xargs -r grep -qE "game\.socket\b" \
  && ! jq -e '.socket == true' "$manifest" >/dev/null; then
  err "the code uses game.socket, so $manifest must declare \"socket\": true"
fi

# --- No npm, no build step --------------------------------------------------
for f in package.json package-lock.json yarn.lock pnpm-lock.yaml node_modules \
         webpack.config.js rollup.config.js rollup.config.mjs vite.config.js \
         vite.config.mjs esbuild.config.js tsconfig.json '*.zip'; do
  [ -z "$(files "$f")" ] || err "$f found: this repo has no npm, build step or built files"
done

# --- JavaScript -------------------------------------------------------------
# Plain `node --check file` can pass a broken ES module, so use stdin instead.
while IFS= read -r f; do
  out=$(node --input-type=module --check < "$f" 2>&1) || { err "syntax error in $f:"; head -5 <<<"$out"; }
done < <(files '*.js' '*.mjs')

# No bundler, so imports are relative and static ones point at real files.
quoted="['\"\`]([^'\"\`]+)['\"\`]"
while IFS=: read -r f path; do
  [ -n "$f" ] || continue
  case "$path" in
    ./*|../*) [ -f "$(dirname "$f")/$path" ] || err "$f imports $path, which does not exist" ;;
    *) err "$f has a non-relative import: $path" ;;
  esac
done < <(files '*.js' '*.mjs' | xargs -r grep -HE "^((import|export|\}).*\bfrom|import)[[:space:]]*$quoted" \
  | sed -E "s/^([^:]+):.*(from|import)[[:space:]]*$quoted.*/\1:\3/")
bad=$(files '*.js' '*.mjs' | xargs -r grep -nE "\bimport\([[:space:]]*$quoted" \
  | grep -vE "\bimport\([[:space:]]*['\"\`]\.{1,2}/")
if [ -n "$bad" ]; then err "non-relative dynamic imports:"; echo "$bad"; fi

# Every template the code names exists, under this repo's own id.
while IFS=/ read -r _ owner p; do
  if [ "$owner" = "$id" ]; then [ -f "$p" ] || err "template $p does not exist"
  elif [ -f "$p" ]; then err "template path ${kind}s/$owner/$p should start with ${kind}s/$id/"
  fi
done < <(files '*.js' '*.mjs' '*.hbs' '*.html' \
  | xargs -r grep -ohE "\b${kind}s/[a-z0-9_-]+/[A-Za-z0-9_/.-]+\.(hbs|html)\b" | sort -u)

# No polling; hooks and sockets keep clients in sync without extra load.
polls=$(files '*.js' '*.mjs' | xargs -r grep -nH "setInterval")
if [ -n "$polls" ]; then err "setInterval found (no polling; use hooks and sockets):"; echo "$polls"; fi

# --- Strings ----------------------------------------------------------------
# Every literal key used in code or templates exists in each language file.
# Keys are recognised by the capitalised first part the files use (MY_MODULE.Title).
langs=$(jq -r '(.languages // [])[] | .path' "$manifest")
[ -n "$langs" ] || err "$manifest declares no languages; put every visible string in lang/en.json"
prefixes=
for lang in $langs; do
  [ -f "$lang" ] || continue
  if ! jq -e 'type == "object"' "$lang" >/dev/null 2>&1; then err "$lang is not valid JSON"; continue; fi
  prefixes+=$(jq -r 'keys[] | split(".")[0] | select(test("^[A-Z][A-Z0-9_-]*$"))' "$lang")$'\n'
done
prefixes=$(sort -u <<<"$prefixes" | grep . | paste -sd'|' -)
if [ -n "$langs" ] && [ -z "$prefixes" ]; then
  err "language keys should start with a prefix in capitals, such as MY_MODULE.Title"
elif [ -n "$prefixes" ]; then
  keys=$(files '*.js' '*.mjs' '*.hbs' '*.html' \
    | xargs -r grep -ohE "['\"\`]($prefixes)\.[A-Za-z0-9_.-]*[A-Za-z0-9_]['\"\`]" | tr -d "'\"\`" | sort -u)
  for lang in $langs; do
    jq -e 'type == "object"' "$lang" >/dev/null 2>&1 || continue
    for key in $keys; do
      # Accept flat ("A.B": "...") and nested ({"A": {"B": "..."}}) files.
      jq -e --arg k "$key" 'has($k) or (try getpath($k / ".") catch null) != null' "$lang" >/dev/null \
        || err "$lang is missing i18n key $key"
    done
  done
fi

# Nothing that isn't built.
soon=$(files '*.js' '*.mjs' '*.hbs' '*.html' 'lang/*.json' | xargs -r grep -niHE "coming soon")
if [ -n "$soon" ]; then err '"Coming Soon" found (hide what is not built):'; echo "$soon"; fi

# --- Styles -----------------------------------------------------------------
# Motion respects prefers-reduced-motion.
if files '*.css' | xargs -r grep -qE '\b(animation|transition)[[:space:]]*:' \
  && ! files '*.css' | xargs -r grep -q 'prefers-reduced-motion'; then
  err "the styles animate but have no prefers-reduced-motion block"
fi

# --- This repo's own checks -------------------------------------------------

# --- Result -----------------------------------------------------------------
if [ "$fail" -eq 0 ]; then echo "All checks passed."; fi
exit "$fail"
