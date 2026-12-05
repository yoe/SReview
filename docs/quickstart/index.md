# TL;DR

**Audience:** event organisers and system administrators. Speakers and
volunteer reviewers use the review steps at the end of the path.

This section is the shortest tested path from a machine with Docker to a
reviewed, transcoded SReview talk. It is deliberately small. It is not a
tutorial and does not explain every concept; the [Tutorial](../tutorial/index.md)
does that.

## What you will end up with

By the end of the [Docker quickstart](docker.md) you will have:

- a local SReview web interface;
- one imported talk from a sample schedule;
- one synthetic recording, detected and cut into a preview;
- a completed review, including the correction round SReview requires
  before release;
- a VP9/Opus WebM file in the output collection;
- a `/released` JSON document that lists the video.

The sample event is **testevent** (the development default), the room is
**main**, and the talk is **A quickstart talk**. The lab uses UTC and the
date 2026-06-01 so that the schedule and the recording filename agree.

## Prerequisites

- Docker with Compose v2.
- `ffmpeg` on the host, to generate the synthetic recording.
- A free TCP port 3000.
- About 15 minutes after the first image build. The first build compiles
  Media::Convert and installs the SReview dependencies, so it takes longer.

!!! warning "Lab only"

    The quickstart uses the development secret and the development
    credentials (`dev@dev.dev` / `dev`). Do not reuse these credentials or
    this configuration for a real event.

## The two paths

The **Docker path is the tested primary path**. It runs the current source
tree in containers and is the path this section verifies.

A Debian package path is planned. It uses the same `sreview-config`,
`sreview-import`, `sreview-detect`, and `sreview-dispatch` commands, but a
different installation step. Until that page exists, use the
[installation documentation](../installation.md) for package details.

## Start here

1. [Docker quickstart](docker.md) - the tested path.
2. [Cheat sheet](cheat-sheet.md) - commands, URLs, and state checks.
3. [Tutorial](../tutorial/index.md) - the same pipeline, explained from
   first principles.

If something fails, start with the common failures at the end of the
Docker page. The lab is disposable; `reset.sh` removes it.
