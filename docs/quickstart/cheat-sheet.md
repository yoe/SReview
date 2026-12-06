# Quickstart cheat sheet

Commands assume you are at the repository root and that the Docker lab has
been seeded. See the [Docker quickstart](docker.md) for that full path, or
the [Debian package quickstart](debian.md) for the system-wide path.

## Stack

| Task | Command |
|---|---|
| Seed the lab | `./docs/examples/quickstart/seed.sh` |
| Start or rebuild | `docker compose up -d --build` |
| Wait for the web container | `curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/` (expect `200`) |
| Show status | `docker compose ps` |
| Show logs | `docker compose logs -f web worker db` |
| Stop the stack | `docker compose stop` |
| Reset everything | `./docs/examples/quickstart/reset.sh` |

The web container initializes the database on startup; wait for the `200`
response before importing the schedule. `reset.sh` runs
`docker compose down -v`; it removes the Docker database volume, including
the development database, and the lab directory.

## Pipeline

| Task | Command |
|---|---|
| Import the schedule | `docker compose exec worker sreview-import` |
| Detect recordings | `docker compose exec worker sreview-detect --verbose` |
| Run the dispatcher | `docker compose exec worker sreview-dispatch` |
| Run the dispatcher for 90 seconds | `docker compose exec worker timeout 90 sreview-dispatch` |
| Show state and progress | `docker compose exec db psql -U sreviewuser -d sreviewdb -c "select id, title, state, progress from talks;"` |

Stop `sreview-dispatch` with Ctrl-C when the talk reaches the state you
need. `timeout` exits with status 124; that is expected.

## Configuration

| Task | Command |
|---|---|
| Read one option | `docker compose exec worker sreview-config --get=anonreviews` |
| Dump the effective configuration | `docker compose exec worker sreview-config --action=dump` |
| Change the image configuration | Edit the `sreview-config` line in `dockerfiles/web/local.Dockerfile`, then `docker compose up -d --build` |
| Change a quickstart override | Edit the `SREVIEW_*` value in `docker-compose.yml`, then `docker compose up -d` |

## URLs and files

| Item | Location |
|---|---|
| Web interface | <http://127.0.0.1:3000/> |
| Login | `dev@dev.dev` / `dev` |
| Review page | `http://127.0.0.1:3000/r/<nonce>` (open it from the overview) |
| Released metadata | <http://127.0.0.1:3000/released> |
| Incoming recording | `docs/examples/quickstart/quickstart-lab/incoming/main/2026-06-01/13:00:00.mp4` |
| Previews | `docs/examples/quickstart/quickstart-lab/public/` |
| Script logs | `docs/examples/quickstart/quickstart-lab/script-output/` |
| Output | `docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm` |

## State checks

| Question | Look at |
|---|---|
| Did detection find the file? | `raw_files`, and `talks.progress` |
| Is a job running? | `talks.state`, `talks.progress` |
| Did the dispatcher handle the state? | `quickstart-lab/script-output/`, or the terminal output |
| Did a script fail? | `docs/examples/quickstart/quickstart-lab/script-output/*.err` |

The expected happy-path states are:

```text
waiting_for_files
cutting
generating_previews
preview
transcoding
done
```

The quickstart skips the optional post-transcode stages. A production
deployment may also visit `notification`, `publishing`, `notify_final`,
`finalreview`, `announcing`, `transcribing`, and `syncing`; see the
[state machine reference](../reference/state-machine.md).
