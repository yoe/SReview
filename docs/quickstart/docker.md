# Docker quickstart

This is the tested path from a source checkout to a reviewed, transcoded
talk. The repository's root `docker-compose.yml` starts one PostgreSQL
database, one web container, and one worker container. The same stack is
used for development and for this quickstart; the quickstart settings are
the defaults in the Compose file.

The first image build can take several minutes because it compiles
Media::Convert and installs SReview's dependencies. After that, the lab
takes about 15 minutes to complete, including the review.

!!! warning "Disposable lab"

    The stack uses the development secret and the development credentials
    (`dev@dev.dev` / `dev`). Do not expose port 3000 to an untrusted
    network, and do not reuse this configuration for a real event.
    `reset.sh` removes the Docker database volume, including the
    development database.

## 1. Create and start the lab

From the repository root:

```bash
./docs/examples/quickstart/seed.sh
```

`seed.sh` creates `docs/examples/quickstart/quickstart-lab/`, copies the
sample schedule, and generates a 65-second synthetic recording. It needs
`ffmpeg` on the host.

Start the stack:

```bash
docker compose up -d --build
```

The containers run as `${UID:-1000}:${GID:-1000}` so the lab files belong
to you. If your user ID is not 1000, pass your IDs explicitly:

```bash
UID=$(id -u) GID=$(id -g) docker compose up -d --build
```

Wait for the web container to start. On startup, the web application
initializes the database and creates the development administrator account
(`dev@dev.dev`, password `dev`). Check that it is ready:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/
```

The expected result is `200`. If the containers are still starting, wait a
few seconds and run the command again. `docker compose logs web db` shows
startup errors.

## 2. Import the schedule

```bash
docker compose exec worker sreview-import
```

The sample schedule is:

```yaml
--8<-- "examples/quickstart/schedule.yaml"
```

Check the imported talk:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks;"
```

Expected:

```text
 id |       title       |       state       | progress
----+-------------------+-------------------+----------
  1 | A quickstart talk | waiting_for_files | waiting
(1 row)
```

`waiting_for_files` is correct at this point. The recording has not been
detected yet.

## 3. Detect the recording

```bash
docker compose exec worker sreview-detect --verbose
```

Expected output includes:

```text
found /srv/sreview/incoming/main/2026-06-01/13:00:00.mp4 ...passes regex ...is new... stored
done
```

Check the state again:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks;"
```

The talk remains in `waiting_for_files`, but `progress` is now `done`. The
dispatcher moves it to the next state.

The sample filename matches the default `parse_re` pattern:

```text
<incoming>/<room><stream>/<year>-<month>-<day>/<hour>:<minute>:<second>.<ext>
```

The room directory is `main`, the date is `2026-06-01`, and the time is
`13:00:00`. The schedule uses the same room and time, the event is
`testevent` (the development default), and the lab sets `file_timezone` to
UTC. If you change one of these values, change all of them.

## 4. Cut and preview the talk

Run the dispatcher in a separate terminal:

```bash
docker compose exec worker sreview-dispatch
```

It polls every ten seconds and prints each job it starts. Wait until the
talk reaches `preview`:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select state, progress from talks;"
```

Expected:

```text
  state  | progress
---------+----------
 preview | waiting
(1 row)
```

Stop the dispatcher with Ctrl-C.

If you prefer a one-shot command, this also works:

```bash
docker compose exec worker timeout 90 sreview-dispatch
```

`timeout` stops the dispatcher after 90 seconds and exits with status 124.
The non-zero status is expected when the time limit is reached.

The cutting and preview scripts write their logs to
`docs/examples/quickstart/quickstart-lab/script-output/`. The preview files
appear under `docs/examples/quickstart/quickstart-lab/public/`, in a path
derived from the talk nonce and the review serial.

## 5. Review the talk

Open <http://127.0.0.1:3000/> and log in:

| Field | Value |
|---|---|
| Email | `dev@dev.dev` |
| Password | `dev` |

The overview lists **A quickstart talk**. Open its review page. The page
plays the main preview; the pre and post context videos appear when the
recording contains time outside the talk. The sample recording starts at
the talk start, so it has post-context but no pre-context video. The
recording has a test pattern and a tone; it is not a real conference
recording.

### First review round

SReview requires at least one correction round before it enables the
release option. This protects against releasing a cut that no human has
reviewed. Complete one round:

1. Select **The video has problems**.
2. Leave **The start time is ok** and **The end time is ok** selected.
   The sample cut already has the correct boundaries.
3. Select **Audio channel 0**.
4. Leave **Audio and video are in sync** selected.
5. Submit the form.

This queues a re-cut. Run the dispatcher again and wait for `preview`:

```bash
docker compose exec worker sreview-dispatch
```

Stop it with Ctrl-C when the state is `preview` again. Reload the review
page. The new preview has the next review serial, and the release option
is now enabled.

### Approve for release

Select **Perfect! Please release it to the world** and submit the form.
The talk moves to `preview` with progress `done`; the dispatcher will
transcode it.

## 6. Transcode and verify the output

Run the dispatcher once more:

```bash
docker compose exec worker sreview-dispatch
```

Wait until the state is `done`:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks;"
```

The quickstart `SREVIEW_STATE_ACTIONS` in `docker-compose.yml` skips the
optional post-transcode stages (`fixuping`, `publishing`, `notify_final`,
`finalreview`, `transcribing`, and `syncing`), so the talk reaches `done`
without notifications or final review. A production deployment must
configure those stages.

The output file is:

```text
docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm
```

Inspect it:

```bash
ffprobe -v error \
  -show_entries format=duration:stream=codec_name,codec_type \
  -of default=nw=1 \
  "docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm"
```

Expected codecs are `vp9` for video and `opus` for audio. The duration is
about 70 seconds: five seconds of opening credits, the one-minute talk,
and five seconds of closing credits.

The released metadata endpoint lists the video:

```bash
curl -s http://127.0.0.1:3000/released
```

It returns a JSON document with a `videos` entry for **A quickstart talk**.

## 7. View and change the configuration

The base configuration is `/etc/sreview/config.pm` in the image. It is
generated by the `sreview-config` line in
`dockerfiles/web/local.Dockerfile`. The root `docker-compose.yml` adds
`SREVIEW_*` environment overrides for the quickstart: the schedule format,
the state actions, the video prefix, the preview extension, the credit
templates, and the timezone. Environment values take precedence over the
file.

The quickstart sets `SREVIEW_VID_PREFIX` to an empty string. The web container
serves the intermediate collection at the site root, so the review page loads
previews from `/<relative-name>/...`. If you serve previews from another
host, set `vid_prefix` to that HTTP(S) base URL instead; it is only the URL
prefix used in the page, not a proxy. See
[serving the intermediate collection](../reference/concepts/architecture.md#serving-the-intermediate-collection).

View one effective value:

```bash
docker compose exec worker sreview-config --get=anonreviews
```

The result is `0` in the lab. View the full effective configuration with:

```bash
docker compose exec worker sreview-config --action=dump
```

To change a value, follow the configuration methods in the repository
`README.md`: edit the `sreview-config` line in
`dockerfiles/web/local.Dockerfile`, or copy `/etc/sreview/config.pm` and
mount it in the `web` and `worker` services. For example, add
`--set=anonreviews=1` to the `sreview-config` line:

```text
RUN cd /usr/src/scripts/ && ./sreview-config --action=update \
    --set=adminpw=dev --set=adminuser=dev@dev.dev \
    --set=secret=INSECURE_DEV_SECRET \
    --set=dbistring=dbi:Pg:dbname=sreviewdb\;host=db\;user=sreviewuser\;password=sreviewpassword \
    --set=api_key=devkey --set=event=testevent --set=anonreviews=1
```

Then rebuild the image:

```bash
docker compose up -d --build
```

Check the value again:

```bash
docker compose exec worker sreview-config --get=anonreviews
```

It now returns `1`. If you change one of the `SREVIEW_*` environment
overrides in `docker-compose.yml` instead, run `docker compose up -d` to
recreate the affected containers.

### What `anonreviews` changes

By default, only authenticated users see the overview and its review
links. Setting `anonreviews` to a true value makes review links
discoverable without credentials.

The review URL itself, `/r/<nonce>`, never requires authentication. In the
default configuration, a person finds that URL after logging in or after
receiving it from a notification; knowing the URL normally follows from
being authenticated or being sent the link, rather than from an
authentication check on the URL. `sreview-notify` is the documented way to
distribute review URLs to speakers or reviewers. See the
[`sreview-notify` reference](../reference/cli/sreview-notify.md) for the
available notification actions.

For the full list of options and their defaults, see the
[configuration reference](../reference/configuration/all-options.md) and
the [`sreview-config` reference](../reference/cli/sreview-config.md).

## 8. Stop and reset

Stop the stack and delete the lab database and files:

```bash
./docs/examples/quickstart/reset.sh
```

!!! danger "Destructive"

    `reset.sh` runs `docker compose down -v`. It removes the Docker
    database volume, including the development database, and removes
    `quickstart-lab/`. Do not run it against anything you want to keep.

## Common failures

### Port 3000 is already in use

Stop the process using port 3000, or change the port mapping for `web` in
`docker-compose.yml` and use the new port in the browser and in the `curl`
commands.

### `sreview-import` cannot find `JSON.pm`

Rebuild the image:

```bash
docker compose up -d --build
```

### The database schema is missing

The web container initializes the database when it starts. If a command
reports `relation "events" does not exist`, the web container has not
finished starting. Wait for the `200` response and run the command again;
`docker compose logs web` shows startup errors.

### No files are detected

`sreview-detect --verbose` prints every file it examines. A file is used
only when its path matches `inputglob` and its name matches `parse_re`,
including the room, date, and time. The lab uses:

```text
docs/examples/quickstart/quickstart-lab/incoming/main/2026-06-01/13:00:00.mp4
```

The schedule uses room `main`, start `2026-06-01 13:00`, and a one-minute
length. The lab sets `file_timezone` to UTC. If the talk is scheduled
outside the recording window, it stays in `waiting_for_files`.

### The talk is stuck in `waiting_for_files`

Check both state and progress:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select state, progress from talks;"
```

If `progress` is `done`, start the dispatcher. If it is `waiting`, detection
has not found enough recording time; rerun `sreview-detect --verbose`.

### The review page says the video is not ready

The talk may have moved on, or the person reviewing may already have
submitted a round. Reload the page, or check the state. The review URL uses
the talk nonce and stays valid across review rounds.

### The release option is disabled

SReview requires one correction round before release. Follow the first
review round above. The release option becomes available after the re-cut.

### The preview video does not play

Use the video URL from the review page. It includes the review serial
(`/0`, `/1`, and so on). A hand-written URL without the serial redirects
to the overview instead of serving the file.

### Transcoding fails with `need postroll or postroll template!`

The quickstart environment sets `SREVIEW_PREROLL_TEMPLATE` and
`SREVIEW_POSTROLL_TEMPLATE` to `title.svg`. If you change the environment
in `docker-compose.yml`, keep those settings. The Inkscape warnings about
Pango and GtkRecentManager are non-fatal.

### The dispatcher appears idle

It sleeps for ten seconds between polls, and each state change can take
another ten seconds. Check the state and the logs in
`docs/examples/quickstart/quickstart-lab/script-output/` before assuming it
is stuck.

## What you have not tested

This path does not exercise email or command notifications, final review,
volunteer workflows, transcription, S3 or SFTP storage, a Distributed
Resource Manager, or a production web server. For more information
on those subjects, please see the [Reference](../reference/index.md) and
the [How-to guides](../how-to/index.md).

!!! note "Tested"

    This page was executed on 2026-12-05 with Docker Compose v5.8.1, the
    root `docker-compose.yml`, and an image built from
    `dockerfiles/web/local.Dockerfile`. The talk reached `done`, the output
    probed as VP9/Opus, and `/released` returned the video entry.
