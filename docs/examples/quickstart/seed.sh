#!/bin/sh
# Create the disposable lab used by the SReview TL;DR quickstart.
#
# Run this from anywhere; the script finds the repository root. It needs
# ffmpeg on the host to generate the synthetic recording. The root
# docker-compose.yml starts the SReview commands in containers.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../../.." && pwd)
LAB="$HERE/quickstart-lab"

if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "ffmpeg is required to generate the synthetic recording." >&2
    exit 1
fi

mkdir -p \
    "$LAB/incoming/main/2026-06-01" \
    "$LAB/output" \
    "$LAB/public" \
    "$LAB/script-output"

cp "$HERE/schedule.yaml" "$LAB/schedule.yaml"

VIDEO="$LAB/incoming/main/2026-06-01/13:00:00.mp4"
if [ ! -f "$VIDEO" ]; then
    echo "Generating a 65-second synthetic recording..."
    ffmpeg -loglevel error -y \
        -f lavfi -i testsrc2=size=320x240:rate=25 \
        -f lavfi -i sine=frequency=440:sample_rate=48000 \
        -t 65 -ac 2 \
        -c:v libx264 -preset ultrafast -pix_fmt yuv420p \
        -c:a aac -b:a 96k \
        "$VIDEO"
fi

echo "Lab ready in $LAB"
echo
echo "Next, from $REPO:"
echo "  docker compose up -d --build"
echo
echo "Then follow docs/quickstart/docker.md."
