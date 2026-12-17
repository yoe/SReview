# Docker

**Audience:** administrators who run SReview from containers or want to use
the development Compose stack as a starting point.

The repository contains two Docker setups:

- a Compose stack for the quickstart and local development;
- packaged service images built from the Debian packages in CI.

The Compose stack is not a production deployment out of the box: it uses
development credentials, bind-mounts the source tree, and runs the web
development server.

## Compose topology

The root `docker-compose.yml` defines three services:

| Service | Purpose |
|---|---|
| `web` | Runs the web application from the local source tree. |
| `db` | PostgreSQL 17.2 with a persistent `postgres_data` volume. |
| `worker` | Runs media commands from the local source tree. |

The `web` service publishes port `3000`; the local image starts the
Mojolicious development server there. The packaged web image instead runs
Hypnotoad on port `8080`.

Both `web` and `worker` use the same local image, built from
`dockerfiles/web/local.Dockerfile`. That image builds Media::Convert from its
Git repository, installs the Perl and media dependencies, and includes
`openai-whisper`.

## Volumes

The Compose stack bind-mounts:

- the source `web`, `lib`, and `scripts` directories;
- the quickstart lab's incoming, public, script-output, and output
  directories;
- the example credit template;
- the schedule file for the worker.

The lab directories live below
`docs/examples/quickstart/quickstart-lab/`. They are part of the tutorial,
not production storage.

For production, put the input, intermediate, and output collections on
persistent shared storage instead of bind mounts. The database volume must
also be persistent.

## Starting the stack

```bash
docker compose up -d --build
```

If bind-mounted files are owned by your user, pass the UID and GID:

```bash
UID=$(id -u) GID=$(id -g) docker compose up -d --build
```

Check startup and logs:

```bash
docker compose ps
docker compose logs web db
```

Run a one-off dispatcher:

```bash
docker compose exec worker sreview-dispatch
```

## Configuration

The Compose file passes configuration through `SREVIEW_*` environment
variables. Values are JSON-encoded, so strings need quotes and hashes need
braces:

```yaml
SREVIEW_SCHEDULE_FORMAT: '"yaml"'
SREVIEW_SCHEDULE_OPTIONS: '{"url":"file:///srv/sreview/schedule.yaml"}'
SREVIEW_STATE_ACTIONS: '{"cutting":"sreview-cut <%== $$talkid %>"}'
```

The doubled `$$` escapes the Compose variable syntax; the container receives
`$talkid`.

Important values in the development stack:

| Variable | Development value |
|---|---|
| `event` (set during image build) | `testevent` |
| `SREVIEW_VID_PREFIX` | empty string, so the web app serves previews |
| `SREVIEW_PREVIEW_EXTEN` | `mp4` |
| `SREVIEW_PREROLL_TEMPLATE`, `SREVIEW_POSTROLL_TEMPLATE` | the example title SVG |
| `SREVIEW_WEB_PID_FILE` | `/tmp/sreview-web.pid` |

The local image also writes development defaults during its build:

- administrator `dev@dev.dev` with password `dev`;
- `secret=INSECURE_DEV_SECRET`;
- `api_key=devkey`.

Do not reuse these values outside the lab.

## Packaged images

The CI Dockerfiles build service images from the Debian packages:

| Image | Entrypoint |
|---|---|
| `common` | Base image with the common package. |
| `detect` | `sreview-detect`. |
| `encoder` | Base for media jobs; adds the encoder package and tools. |
| `master` | `sreview-dispatch`. |
| `web` | Hypnotoad serving `sreview-web` on port `8080`. |
| `master-kube` | Dispatch image with `kubectl` and kubequeue templates. |

The `master-kube` image is intended for the Kubernetes dispatch pattern; see
the templates under `dockerfiles/master-kube/`.

These images install `/etc/sreview/config.pm` from the image build or expect
it through a mounted configuration. They do not include the development
credentials or lab volumes.

## Production notes

- Replace the development secret, API key, and administrator password.
- Use persistent volumes or shared storage for the collections and database.
- Put the web image behind a reverse proxy; it listens on port `8080`.
- Do not run the Mojolicious development server in production.
- Keep the PostgreSQL data volume backed up.
- Mount a real `/etc/sreview/config.pm` or provide equivalent environment
  variables.
- Synchronize the configuration across `web`, `master`, and `encoder`
  containers.

## Common failures

- **Port 3000 is already in use.** Stop the conflicting process or change the
  Compose port mapping.
- **Files are not writable.** Set `UID` and `GID`, or fix the ownership of the
  bind-mounted lab directories.
- **The web service cannot reach the database.** Wait for the `db` health
  check, or check `dbistring`.
- **No media jobs run.** Run `sreview-dispatch` in the `worker` service; the
  worker container itself just sleeps.
- **The review page has no videos.** Check `SREVIEW_VID_PREFIX` and the
  mounted public directory.
- **State actions fail to render.** Check the JSON quoting and the doubled
  `$$` for Compose.
- **The local image build fails.** It clones and builds Media::Convert; check
  network access and the `MC_REPO` build argument.
- **The production web image is unreachable.** It listens on `8080`, not the
  development port `3000`.

## See also

- [Docker quickstart](../../quickstart/docker.md)
- [Reverse proxy](reverse-proxy.md)
- [Debian packages](debian-packages.md)
- [Configuration sources and precedence](../configuration/index.md)
- [Files and collections](../files/index.md)
