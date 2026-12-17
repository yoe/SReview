#!/bin/sh
# Stop the Docker stack and delete its database volume and the quickstart
# lab files. This also removes the development database volume.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../../.." && pwd)
cd "$REPO"

docker compose down -v --remove-orphans 2>/dev/null || true

# Earlier runs may have created root-owned files in the lab. Remove the
# directory from a throwaway container as well as with the host user.
if [ -d "$HERE/quickstart-lab" ]; then
    docker run --rm -v "$HERE:/work" debian:stable-slim \
        rm -rf /work/quickstart-lab 2>/dev/null ||
        rm -rf "$HERE/quickstart-lab" 2>/dev/null || true
fi

echo "Removed the Docker containers, database volume, and quickstart lab."
