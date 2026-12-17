# 2. Set up a lab

**Goal:** run a local SReview instance, log in, inspect the database, and
learn where the files and configuration live.

This chapter uses the tested Docker quickstart lab. It does not import a
schedule or process a recording yet; it gets the web interface, database,
and worker running and verifies that they can talk to each other.

## What you will have

At the end of the chapter:

- a PostgreSQL database with the SReview schema and one development
  administrator;
- a Mojolicious web interface on <http://127.0.0.1:3000/>;
- a worker container for the per-state command-line tools;
- a disposable lab directory with input, intermediate, output, and log
  locations;
- an empty overview page, because no schedule has been imported yet.

## Before you start

You need:

- Docker with Compose v2;
- `ffmpeg` on the host, to generate the synthetic recording;
- a free TCP port 3000;
- the repository checked out.

The first `docker compose up --build` builds the SReview image and can take
several minutes. Later starts use the cached image. The lab is disposable:
its database volume and files are meant to be removed and recreated.

This tutorial uses the Docker lab because it is the path that has been
executed end to end. If you already have SReview installed from Debian
packages, the concepts and checks in this chapter still apply, but the
Docker commands do not. The [installation documentation](../how-to/install-single-host.md)
covers the package material; the package installation path is not exercised
here.

## 1. Create the lab

From the repository root:

```bash
./docs/examples/quickstart/seed.sh
```

The script creates `docs/examples/quickstart/quickstart-lab/`, copies the
sample schedule, and generates a 65-second synthetic recording. It does not
import the schedule or process the recording.

The lab maps to the SReview storage locations like this:

| Host path | Container path | SReview role |
|---|---|---|
| `quickstart-lab/incoming/` | `/srv/sreview/incoming/` | Input collection: raw recordings. |
| `quickstart-lab/public/` | `/srv/sreview/web/public/` | Intermediate collection (`pubdir`): cut fragments, previews, and credit images served by the web interface. |
| `quickstart-lab/output/` | `/srv/sreview/output/` | Output collection: final transcoded files. |
| `quickstart-lab/script-output/` | `/srv/sreview/script-output/` | Logs from the per-state scripts. |
| Container `/tmp` | `/tmp` | `workdir`: temporary files for cutting and transcoding. |

The input collection currently contains:

```text
quickstart-lab/incoming/main/2026-06-01/13:00:00.mp4
```

The schedule describes the event `testevent`, the room `main`, and one talk.
The recording filename matches the room, date, and time in the schedule.
Chapter 5 uses that connection.

## 2. Start the stack

From the repository root:

```bash
docker compose up -d --build
```

If your user ID is not 1000, pass your IDs so the lab files are owned by
you:

```bash
UID=$(id -u) GID=$(id -g) docker compose up -d --build
```

The Compose file starts three services:

| Service | Role |
|---|---|
| `db` | PostgreSQL 17.2 with the `sreviewdb` database. |
| `web` | The Mojolicious web interface. On startup it applies the database migrations and creates the development administrator. |
| `worker` | A long-lived shell container that puts the per-state command-line tools on `PATH` and waits. It is where `sreview-import`, `sreview-detect`, and the other commands run. |

The worker is not the dispatcher. `sreview-dispatch` is a command you start
yourself when you want the pipeline to advance; chapter 10 covers running
it continuously.

Wait for the web container to start. On startup, the web application
initializes the database and creates the development administrator account
(`dev@dev.dev`, password `dev`). Check that it is ready:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/
```

The expected result is `200`. If it is not ready yet, wait a few seconds and
run the command again. `docker compose logs web db` shows startup errors.

Check the running services:

```bash
docker compose ps
```

The expected result is `db`, `web`, and `worker`, all running.

## 3. Log in and open the overview

Open <http://127.0.0.1:3000/> and log in:

| Field | Value |
|---|---|
| Email | `dev@dev.dev` |
| Password | `dev` |

The login redirects to the overview. The overview is empty: the database
has an administrator but no event or talk yet. The sample event is named in
the configuration (`testevent`), but the schedule has not been imported.

This is the same account the quickstart uses. It is a development account,
not a real authentication setup.

## 4. Inspect the database

The web container created the schema on startup. List the tables:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb -c '\dt'
```

The output includes tables for events, rooms, tracks, speakers, talks, raw
files, corrections, users, and configuration properties, plus the migration
table.

Check the administrator account:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select email, isadmin from users;"
```

Expected:

```text
    email    | isadmin
-------------+---------
 dev@dev.dev | t
(1 row)
```

Check that there are no talks yet:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select count(*) from talks;"
```

The count is `0`. Chapter 4 imports the schedule and changes that.

The database is the coordination point: the web interface, the worker
commands, and the dispatcher all read and update the same tables.

## 5. Inspect the configuration

The effective configuration combines the image's
`/etc/sreview/config.pm` with the `SREVIEW_*` environment overrides in the
root `docker-compose.yml`. Environment values take precedence.

Read two values from the worker container:

```bash
docker compose exec worker sreview-config --get=event
docker compose exec worker sreview-config --get=schedule_format
```

Expected:

```text
"testevent"
"yaml"
```

The first value comes from the image configuration. The second is a
quickstart override in Compose, because the sample schedule is YAML rather
than the default Pentabarf format.

Print the full effective configuration with:

```bash
docker compose exec worker sreview-config --action=dump
```

`SReview::Config` looks for `$SREVIEW_WDIR/config.pm` when `SREVIEW_WDIR`
is set, and otherwise falls back to `/etc/sreview/config.pm`. The lab uses
`/etc/sreview/config.pm`. The image generates that file from the
`sreview-config` line in `dockerfiles/web/local.Dockerfile`.

To change the image configuration, use the methods in the repository
`README.md` and the [quickstart configuration
section](../quickstart/docker.md). To change a quickstart override, edit
the `SREVIEW_*` value in
`docker-compose.yml` and recreate the affected container with
`docker compose up -d`. The [`sreview-config`
reference](../reference/cli/sreview-config.md) lists the CLI actions, and
the [configuration reference](../reference/configuration/all-options.md)
lists every option.

## Exercise

1. Start the stack if it is not already running.
2. Confirm that the web interface returns `200`.
3. Log in as `dev@dev.dev` with password `dev`.
4. Run the `\dt`, `users`, and `talks` queries from this chapter.
5. Read `event` and `schedule_format` with `sreview-config`.
6. Confirm that the overview is still empty.

## Checkpoint

You should be able to show:

- `db`, `web`, and `worker` running;
- HTTP `200` from the web interface;
- the `dev@dev.dev` administrator in the `users` table;
- zero rows in `talks`;
- `"testevent"` and `"yaml"` from `sreview-config`.

If those checks pass, the lab is ready for the next chapters.

## If it went wrong

### Port 3000 is already in use

Stop the other process, or change the `web` port mapping in
`docker-compose.yml` and use the new port in the browser and in the `curl`
commands.

### The web container is not ready

`docker compose logs web db` shows startup errors. If the database is still
starting, wait and check the `200` response again. The web container
initializes the schema; there is no separate initialization step.

### The containers cannot write the lab files

The quickstart containers run as `${UID:-1000}:${GID:-1000}`. If your user
ID is not 1000, start the stack with
`UID=$(id -u) GID=$(id -g) docker compose up -d --build`.

### Docker or ffmpeg is missing

Install Docker with Compose and `ffmpeg` on the host. The seed script needs
`ffmpeg` to generate the synthetic recording.

### Starting over

To stop the stack without deleting anything:

```bash
docker compose stop
```

To remove the containers, the Docker database volume, and the lab files:

```bash
./docs/examples/quickstart/reset.sh
```

The reset is destructive; it also removes the development database volume.
The [quickstart common
failures](../quickstart/docker.md#common-failures) cover more startup
problems.

## What you learned

- SReview has a web interface, a PostgreSQL database, and a worker for the
  per-state commands.
- The web application initializes the database and the development
  administrator on startup.
- The lab uses the input, intermediate, output, and script-output
  locations, plus a temporary work directory.
- Configuration comes from a config file plus environment overrides, and
  environment values take precedence.
- The database has no talks until a schedule is imported.

## Next

[Chapter 3: Create an event, room, and admin
user](03-config-event-admin.md) imports the sample event and creates an
administrator in the running lab. The [Docker
quickstart](../quickstart/docker.md) shows the same import step if you want
to run it outside the tutorial.

Keep the stack running for the next chapter. If you stop it, start it again
with `docker compose up -d`; the lab files and database volume remain.
