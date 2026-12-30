#!/usr/bin/env bash
# Post a note through the API, take the stack down, bring it back up, and read
# the note back. Prints what happened, and writes the numbers to GITHUB_OUTPUT
# when it runs on GitHub Actions.
#
# usage: scripts/compose-demo.sh <compose-file> <project-name> [--build]
set -uo pipefail

compose_file="$1"
project="$2"
build_flag="${3:-}"
port="${PORT:-3000}"
base="http://127.0.0.1:${port}"

dc() {
  docker compose --project-directory . --project-name "$project" --file "$compose_file" "$@"
}

note_out() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    echo "$1=$2" >>"$GITHUB_OUTPUT"
  fi
}

wait_for_app() {
  local label="$1"
  local start=$SECONDS
  for _ in $(seq 1 120); do
    if curl -fsS --max-time 2 "$base/healthz" >/dev/null 2>&1; then
      echo "$label: the api answered /healthz after $((SECONDS - start))s"
      return 0
    fi
    sleep 1
  done
  echo "$label: the api never answered /healthz"
  dc logs app | tail -30
  return 1
}

rows() {
  curl -fsS "$base/api/notes" | jq 'length'
}

echo "== $project: fresh start, nothing left over from an earlier run"
dc down --volumes --remove-orphans >/dev/null 2>&1 || true

echo "== $project: bring the stack up"
# shellcheck disable=SC2086
dc up -d $build_flag
wait_for_app "first start" || exit 1
first_wait="$(dc logs app 2>&1 | grep -o 'db ready after [0-9]*ms (attempts: [0-9]*)' | head -1)"
first_wait_ms="$(printf '%s' "${first_wait:-}" | grep -o 'after [0-9]*' | grep -o '[0-9]*' | head -1)"
echo "$project: app-side wait on the first start: ${first_wait:-not logged}"

echo "== $project: post a note"
post="$(curl -fsS -X POST "$base/api/notes" -H 'content-type: application/json' \
  -d '{"text":"this note should outlive a compose down and up"}')"
echo "$post" | jq .
rows_before="$(rows)"
echo "$project: rows before down/up: $rows_before"

echo "== $project: docker compose down (no -v, so named volumes would be kept)"
dc down

volumes="$(docker volume ls --filter "label=com.docker.compose.project=$project" \
  --format '{{.Name}} ({{.Driver}})' | tr '\n' ' ')"
echo "== $project: volumes the project left behind: ${volumes:-none}"

echo "== $project: bring it back up"
dc up -d
wait_for_app "second start" || exit 1

rows_after="$(rows)"
body="$(curl -fsS "$base/api/notes")"
echo "$project: rows after down/up: $rows_after"
echo "$project: what the api returns now: $body"

app_wait="$(dc logs app 2>&1 | grep -o 'db ready after [0-9]*ms (attempts: [0-9]*)' | tail -1)"
echo "$project: app-side wait for postgres: ${app_wait:-not logged}"
app_wait_ms="$(printf '%s' "${app_wait:-}" | grep -o 'after [0-9]*' | grep -o '[0-9]*' | head -1)"
app_wait_ms="${app_wait_ms:-0}"

note_out rows_before "$rows_before"
note_out first_wait "${first_wait_ms:-0}"
note_out rows_after "$rows_after"
note_out app_wait "$app_wait_ms"

{
  echo ""
  echo "### $project"
  echo ""
  echo '```'
  echo "POST /api/notes        -> $(echo "$post" | tr -d '\n')"
  echo "rows before down/up    -> $rows_before"
  echo "volumes after down     -> ${volumes:-none}"
  echo "rows after down/up     -> $rows_after"
  echo "GET /api/notes after   -> $body"
  echo "first-start app wait   -> ${first_wait:-not logged}"
  echo "second-start app wait  -> ${app_wait:-not logged}"
  echo '```'
} >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
