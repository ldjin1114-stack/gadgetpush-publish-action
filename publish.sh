#!/usr/bin/env bash
# Uploads one firmware file to GadgetPush. action.yml passes everything in through the environment,
# so no input is ever pasted into a command.
set -euo pipefail

fail() { echo "::error::$1"; exit 1; }

[ -n "${GP_TOKEN:-}" ] || fail "The token is empty. Add your API token as a repository secret and pass it as token."
[[ "${GP_PROJECT:-}" =~ ^[0-9]+$ ]] || fail "project has to be a number. It is the id in the address of the project page."
[ -n "${GP_VERSION:-}" ] || fail "The version is empty."
[[ "${GP_ROLLOUT:-100}" =~ ^[0-9]+$ ]] && [ "$GP_ROLLOUT" -ge 1 ] && [ "$GP_ROLLOUT" -le 100 ] || fail "rollout has to be a number from 1 to 100."

# Exactly one file. A pattern that matches several would publish one of them by chance.
files=()
if [ -f "${GP_FILE:-}" ]; then
  files=("$GP_FILE")
elif [ -n "${GP_FILE:-}" ]; then
  while IFS= read -r f; do [ -f "$f" ] && files+=("$f"); done < <(compgen -G "$GP_FILE" || true)
fi
[ "${#files[@]}" -gt 0 ] || fail "No file at ${GP_FILE:-(empty)}. Did the build step run, and is the path right?"
[ "${#files[@]}" -eq 1 ] || fail "${GP_FILE} matches ${#files[@]} files. Name one: ${files[*]}"
file="${files[0]}"

# A board that reports another version than the release would download the same file again and again.
if [ "$(head -c 1 "$file" | od -An -tx1 | tr -d ' ')" = e9 ] && ! grep -aqF -- "$GP_VERSION" "$file"; then
  echo "::warning::The text $GP_VERSION is not in $file. If the boards report another version, they will download this release again. Compile the same text into the firmware."
fi

sha=$( (sha256sum "$file" 2>/dev/null || shasum -a 256 "$file") | cut -d' ' -f1 | tr -d '\\')
answer=$(mktemp)
trap 'rm -f "$answer"' EXIT

# The token goes in through standard input, so it does not show up in the list of processes.
code=$(printf 'Authorization: Bearer %s\n' "$GP_TOKEN" | curl -sS -o "$answer" -w '%{http_code}' \
  --connect-timeout 20 --max-time 300 -H @- \
  --form-string "version=$GP_VERSION" --form-string "channel=${GP_CHANNEL:-stable}" \
  --form-string "rollout=$GP_ROLLOUT" --form-string "notes=${GP_NOTES:-}" \
  -F "file=@\"$file\";filename=firmware.bin" \
  "${GP_HOST%/}/api/v1/projects/$GP_PROJECT/releases") || fail "Could not reach $GP_HOST."

if [ "$code" != 201 ]; then
  why=$(tr -d '\r\n' < "$answer" | sed -nE 's/^.*"(error|detail)": *"(([^"\\]|\\.)*)".*$/\2/p' | sed 's/\\"/"/g' | cut -c1-400)
  case "$code" in
    401) fail "The token was refused (401). Make a new one on the account page and update the repository secret." ;;
    404) fail "There is no project $GP_PROJECT in this account (404)." ;;
    429) fail "Too many requests (429). Try again in a minute." ;;
    *) fail "Not published ($code): ${why:-no reason given}" ;;
  esac
fi

id=$(grep -o '"id": *[0-9]*' "$answer" | head -1 | grep -o '[0-9]*$')
{ echo "release-id=$id"; echo "sha256=$sha"; } >> "${GITHUB_OUTPUT:-/dev/null}"
page="${GP_HOST%/}/app/p/$GP_PROJECT"
echo "Published $GP_VERSION to ${GP_CHANNEL:-stable}, $GP_ROLLOUT% of the boards (release $id, sha256 $sha)"
cat >> "${GITHUB_STEP_SUMMARY:-/dev/null}" <<SUMMARY
**$GP_VERSION is published.** Each board fetches it at its next check.

| Channel | Share of the boards | Release | SHA-256 |
| --- | --- | --- | --- |
| ${GP_CHANNEL:-stable} | $GP_ROLLOUT% | $id | \`$sha\` |

[See which boards have it]($page)
SUMMARY
