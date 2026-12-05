#!/bin/sh
# End-to-end smoke test for the TL;DR Docker quickstart.
#
# Requires Docker with Compose, curl, and ffmpeg on the host. It builds the
# image if needed, runs the full detected-cut-preview-review-transcode flow,
# and verifies the output and /released response.
#
# Set KEEP_LAB=1 to leave the services and lab directory in place for
# debugging.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd)
EXAMPLES="$REPO/docs/examples/quickstart"
COMPOSE="docker compose"

if [ ! -d "$EXAMPLES" ]; then
    echo "Cannot find docs/examples/quickstart under $REPO" >&2
    exit 1
fi

cd "$REPO"

cleanup() {
    if [ "${KEEP_LAB:-0}" = "1" ]; then
        echo "KEEP_LAB=1: leaving $EXAMPLES/quickstart-lab in place" >&2
    else
        "$EXAMPLES/reset.sh" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

state() {
    $COMPOSE exec -T db psql -U sreviewuser -d sreviewdb -Atc \
        "select state from talks where id=1"
}

fail() {
    echo "FAILED: $*" >&2
    $COMPOSE exec -T db psql -U sreviewuser -d sreviewdb \
        -c "select id, title, state, progress from talks;" >&2 || true
    echo "See $EXAMPLES/quickstart-lab/script-output/ for script logs." >&2
    exit 1
}

echo "== reset the Docker stack =="
"$EXAMPLES/reset.sh" >/dev/null 2>&1 || true

echo "== seed the lab =="
"$EXAMPLES/seed.sh" >/dev/null

echo "== start the stack =="
$COMPOSE up -d --build

for _ in $(seq 1 60); do
    if curl -fsS http://127.0.0.1:3000/ >/dev/null 2>&1; then
        break
    fi
    sleep 1
done
curl -fsS http://127.0.0.1:3000/ >/dev/null || fail "web interface did not start"

echo "== import the schedule =="
$COMPOSE exec -T worker sreview-import

echo "== detect the recording =="
$COMPOSE exec -T worker sreview-detect --verbose

echo "== cut and preview =="
$COMPOSE exec -T worker timeout 120 sreview-dispatch >/dev/null 2>&1 || true
[ "$(state)" = "preview" ] || fail "expected preview, got $(state)"

NONCE=$($COMPOSE exec -T db psql -U sreviewuser -d sreviewdb -Atc \
    "select nonce from talks where id=1")

echo "== preview video URL =="
DATA=$(curl -fsS "http://127.0.0.1:3000/r/$NONCE/data")
FILENAME=$(printf '%s' "$DATA" | sed -n 's/.*"filename":"\([^"]*\)".*/\1/p')
[ -n "$FILENAME" ] || fail "review data does not contain a preview filename"
curl -fsS -o /dev/null "http://127.0.0.1:3000/$FILENAME" ||
    fail "preview $FILENAME is not served"

echo "== first review round =="
curl -fsS -X POST \
    --data-urlencode "serial=0" \
    --data-urlencode "video_state=not_ok" \
    --data-urlencode "start_time=start_time_ok" \
    --data-urlencode "start_time_corrval=0" \
    --data-urlencode "end_time=end_time_ok" \
    --data-urlencode "end_time_corrval=0" \
    --data-urlencode "audio_channel=0" \
    --data-urlencode "av_sync=av_ok" \
    "http://127.0.0.1:3000/r/$NONCE/update" >/dev/null

echo "== re-cut =="
$COMPOSE exec -T worker timeout 120 sreview-dispatch >/dev/null 2>&1 || true
[ "$(state)" = "preview" ] || fail "expected preview after re-cut, got $(state)"

SERIAL=$($COMPOSE exec -T db psql -U sreviewuser -d sreviewdb -Atc \
    "select max(property_value::int) from corrections where talk=1 and property=(select id from properties where name='serial')")

echo "== approve =="
curl -fsS -X POST \
    --data-urlencode "serial=$SERIAL" \
    --data-urlencode "video_state=ok" \
    "http://127.0.0.1:3000/r/$NONCE/update" >/dev/null

echo "== transcode =="
$COMPOSE exec -T worker timeout 300 sreview-dispatch >/dev/null 2>&1 || true
[ "$(state)" = "done" ] || fail "expected done, got $(state)"

OUTPUT="$EXAMPLES/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm"
[ -s "$OUTPUT" ] || fail "output file $OUTPUT is missing or empty"

echo "== verify output =="
$COMPOSE exec -T worker ffprobe -v error \
    -show_entries format=duration:stream=codec_name \
    -of default=nw=1 \
    "/srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.webm"

echo "== verify released metadata =="
curl -fsS http://127.0.0.1:3000/released | grep -q '"title":"A quickstart talk"' ||
    fail "/released does not list the talk"

echo "Quickstart e2e passed."
