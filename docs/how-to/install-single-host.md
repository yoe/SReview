# Install SReview on a single host

**Goal:** install a working SReview instance on one Debian host for a real
event.

**Audience:** Debian system administrators.

## When to use this

Use this when one machine will run the database, web interface, dispatcher,
encoder, and detection. For a disposable lab, use the
[Debian quickstart](../quickstart/debian.md). For multiple hosts, see
[scaling and multiple hosts](../reference/deployment/scaling.md).

## Prerequisites

- A Debian 13 (Trixie) host with root or sudo access.
- Enough disk space for raw recordings, intermediate files, and output.
- A schedule in a supported format.
- A hostname for the web interface, and optionally TLS termination through a
  reverse proxy.
- Ports for HTTPS and, if used, Grid Engine.

## Steps

### 1. Install PostgreSQL and dbconfig-common

```bash
sudo apt update
sudo apt install -y --no-install-recommends \
  dbconfig-common dbconfig-pgsql postgresql curl
```

### 2. Install SReview

```bash
sudo apt install -y --no-install-recommends \
  sreview-web sreview-master sreview-encoder sreview-detect
```

When `sreview-master` asks whether to configure a database with
dbconfig-common, answer **Yes**, choose PostgreSQL, and accept the generated
database and user unless you have a reason to change them. This creates the
database, writes `dbistring`, and initializes the schema.

### 3. Create the collections

```bash
sudo install -d -o sreview -g sreview \
  /srv/sreview/incoming \
  /srv/sreview/web/public \
  /srv/sreview/output \
  /srv/sreview/script-output
```

Put raw recordings below `/srv/sreview/incoming`, using the directory layout
expected by `inputglob` and `parse_re`. See
[detection and filename conventions](../reference/detection/index.md).

### 4. Configure the event and collections

```bash
sudo sreview-config \
  --set=event='myconf' \
  --set=inputglob='/srv/sreview/incoming/*/*/*' \
  --set=pubdir=/srv/sreview/web/public \
  --set=outputdir=/srv/sreview/output \
  --set=script_output=/srv/sreview/script-output \
  --set=schedule_format=yaml \
  --action=update
```

Set the structured schedule options through an environment override:

```bash
sudo env \
  SREVIEW_SCHEDULE_OPTIONS='{"url":"file:///srv/sreview/schedule.yaml"}' \
  sreview-config --action=update
```

Adjust the schedule format and URL. Keep `vid_prefix` at its default
`/video` only if a proxy or web server maps `/video/` to `pubdir`.
Otherwise set it to an empty string and let the web service serve
`pubdir` at the site root.

### 5. Configure credits and state actions

Point `preroll_template` and `postroll_template` at your credit templates.
Keep the default `state_actions` for cutting, previews, and transcoding, and
add the optional stages you use:

- `notification` for review mail;
- `uploading` and `publishing` for publication;
- `finalreview` and `notify_final` for final review;
- `transcribing` and `syncing` if used;
- `injecting` if speakers can upload replacements.

Use `sreview-skip` for stages you do not use.

### 6. Create the administrator

Either set `adminuser` and `adminpw` before database initialization, or
create the account now:

```bash
sudo sreview-user -d --action=create -u you@example.org
```

Change the generated password after the first login.

### 7. Start the services

```bash
sudo systemctl enable --now sreview-web
```

Start the dispatcher only after installing Grid Engine or adjusting the
packaged unit. The unit declares a hard requirement on
`gridengine-master.service`:

```bash
sudo systemctl enable --now sreview-dispatch
```

The detection cron job is installed by `sreview-detect` and runs every 30
minutes.

## Verify

Check the services:

```bash
systemctl status sreview-web
systemctl status sreview-dispatch
```

Check the web interface:

```bash
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/
curl -fsS http://127.0.0.1:8080/released
```

Import the schedule and run detection:

```bash
sudo sreview-import
sudo sreview-detect --verbose
```

Open the web interface through your proxy, log in, and confirm that the
talks imported from the schedule appear. Run one test talk through the
pipeline before relying on the installation.

If the web service fails on Debian 13 with a JSON::Validator cache error,
create the OpenAPI cache link described in the
[Debian quickstart](../quickstart/debian.md#2-create-the-missing-openapi-cache-link).

## Roll back

Stop the services and remove the database and media if the host was only a
test:

```bash
sudo systemctl disable --now sreview-web sreview-dispatch
sudo apt purge sreview-web sreview-master sreview-encoder sreview-detect
sudo -u postgres dropdb sreview
sudo rm -rf /srv/sreview
```

Do not remove `/srv/sreview` until you have confirmed that the input
recordings are backed up elsewhere.

## Related

- [Debian package quickstart](../quickstart/debian.md)
- [Installation](../installation.md)
- [Debian packages](../reference/deployment/debian-packages.md)
- [Systemd services and cron](../reference/deployment/systemd.md)
- [Reverse proxy](../reference/deployment/reverse-proxy.md)
- [Configuration options](../reference/configuration/all-options.md)

## Notes

- Tested on Debian 13 (Trixie) with SReview 0.11.1-1 on 2026-12-08: package
  installation, dbconfig-common setup, collection creation, configuration,
  administrator creation, web startup, direct login, schedule import, and
  detection. The reverse-proxy and dispatcher steps were not part of that
  test.
- Use a reverse proxy for TLS; do not expose port 8080 directly.
- The packaged `sreview-dispatch` unit requires
  `gridengine-master.service`. Adjust it if Grid Engine is not installed.
- For production, back up the database, output collection, configuration,
  and templates before importing the real schedule.
