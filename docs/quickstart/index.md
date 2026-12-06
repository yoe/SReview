# TL;DR

**Audience:** event organisers and system administrators. Speakers and
volunteer reviewers use the review steps at the end of the path.

This section is the shortest tested path from Debian packages or Docker to
a reviewed, transcoded SReview talk. It is deliberately small. It is not a
tutorial and does not explain every concept; the [Tutorial](../tutorial/index.md)
does that.

## What you will end up with

By the end of either quickstart you will have:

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

For the Docker path:

- Docker with Compose v2.
- `ffmpeg` on the host, to generate the synthetic recording.
- A free TCP port 3000.
- About 15 minutes after the first image build. The first build compiles
  Media::Convert and installs the SReview dependencies, so it takes longer.

For the Debian package path:

- Debian 13 (Trixie) on a disposable VM or test host.
- `sudo` access.
- `ffmpeg`, PostgreSQL, and the Debian SReview packages.
- A free TCP port 8080.
- About 2 GB of disk space for the packages and the sample output.

!!! warning "Lab only"

    The quickstart uses the development secret and the development
    credentials (`dev@dev.dev` / `dev`). Do not reuse these credentials or
    this configuration for a real event. The Debian path also installs
    packages and creates a database on the host; use a disposable VM.

## The two paths

The **Docker path is the shortest primary path**. It runs the current source
tree in containers and does not modify the host. The **Debian package path**
installs the packaged SReview services and is the closer match to a
production Debian host.

## Start here

1. [Docker quickstart](docker.md) - the isolated, container-based path.
2. [Debian package quickstart](debian.md) - the packaged system-wide path.
3. [Cheat sheet](cheat-sheet.md) - commands, URLs, and state checks.
4. [Tutorial](../tutorial/index.md) - the same pipeline, explained from
   first principles.

If something fails, start with the common failures at the end of the
quickstart you are using. The Docker lab is disposable; `reset.sh` removes
it. The Debian path modifies the host and has its own cleanup section.
