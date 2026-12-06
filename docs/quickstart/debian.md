# Debian package quickstart

**Audience:** Debian system administrators who want the shortest tested path
from Debian packages to a reviewed, transcoded SReview talk.

This path installs SReview system-wide on one Debian host. Use a disposable
virtual machine or test host: it creates a PostgreSQL database, a `sreview`
system user, `/etc/sreview/config.pm`, and directories under `/srv/sreview`.
For an isolated Docker lab instead, use the [Docker quickstart](docker.md).

The sample event is **testevent**, the room is **main**, and the talk is
**A quickstart talk**. The sample uses UTC and the date 2026-06-01, so the
schedule and recording filename agree.

## 1. Install the packages

The path is tested on Debian 13 (Trixie). Run:

```bash
sudo apt update
sudo apt install -y --no-install-recommends \
  dbconfig-common dbconfig-pgsql postgresql
sudo apt install -y --no-install-recommends \
  sreview-web sreview-master sreview-encoder sreview-detect
```

When the `sreview-master` package asks whether to configure a database with
`dbconfig-common`, answer **Yes**. Accept PostgreSQL as the database type,
the database name `sreview`, and the database user `sreview`. You can leave
the application password blank to have dbconfig-common generate one. It
creates the database and user, writes the connection string into SReview's
configuration, and initializes the schema.

The package also creates the `sreview` system user and
`/etc/sreview/config.pm`. The web service may fail to start before the
database and configuration exist; section 6 restarts it.

## 2. Create the missing OpenAPI cache link

The `libjson-validator-perl` package in Debian 13 (Trixie) is missing the
OpenAPI 3.0 schema cache link. SReview's web interface fails to start until
that link exists.[^json-validator] Create it:

```bash
sudo ln -s /usr/share/openapi-specification/schemas/v3.0/schema.yaml \
  /usr/share/perl5/JSON/Validator/cache/a516498b60c53096b2ce2cd83ebe0abc
```

Check that the packaged module loads:

```bash
perl -MJSON::Validator -e 'print $JSON::Validator::VERSION, "\n"'
```

Expected: `5.15` from the Trixie package. The cache link fixes the schema
lookup; the version number does not change.

### Alternative: install JSON::Validator from CPAN

If you prefer not to patch the packaged module, install JSON::Validator
from CPAN instead of creating the symlink:

```bash
sudo apt install -y --no-install-recommends cpanminus build-essential
sudo cpanm --notest JSON::Validator
perl -MJSON::Validator -e 'print $JSON::Validator::VERSION, "\n"'
```

Expected: a version newer than the Debian package, for example `5.19`. The
CPAN installation is in `/usr/local` and takes precedence over the packaged
module. The rest of this quickstart uses the cache-link path, which needs no
extra Perl modules.

## 3. Confirm the database

dbconfig-common creates the database and user during the package install.
Confirm that it is reachable:

```bash
sudo -u postgres psql -d sreview -c 'select 1;'
```

If this fails, see
[dbconfig-common did not create the database](#dbconfig-common-did-not-create-the-database)
in the failure section. The main path does not create or configure the
database by hand.

## 4. Create the collections and sample files

Create the input, intermediate, output, and script-output directories:

```bash
sudo install -d -o sreview -g sreview \
  /srv/sreview/incoming \
  /srv/sreview/web/public \
  /srv/sreview/output \
  /srv/sreview/script-output
sudo install -d -o sreview -g sreview \
  /srv/sreview/incoming/main/2026-06-01
```

Copy the sample schedule and credit template from the repository:

```bash
sudo install -o sreview -g sreview \
  docs/examples/quickstart/schedule.yaml /srv/sreview/schedule.yaml
sudo install -o sreview -g sreview \
  docs/examples/quickstart/title.svg /srv/sreview/title.svg
```

Generate the same synthetic recording used by the Docker lab:

```bash
ffmpeg -loglevel error -y \
  -f lavfi -i testsrc2=size=320x240:rate=25 \
  -f lavfi -i sine=frequency=440:sample_rate=48000 \
  -t 65 -ac 2 \
  -c:v libx264 -preset ultrafast -pix_fmt yuv420p \
  -c:a aac -b:a 96k \
  /tmp/13:00:00.mp4
sudo install -o sreview -g sreview \
  /tmp/13:00:00.mp4 \
  /srv/sreview/incoming/main/2026-06-01/13:00:00.mp4
```

## 5. Configure SReview

The `sreview-web` package postinst generated a random `secret`. The
`sreview-config --action=update` calls below read and rewrite the existing
configuration, so they preserve that secret; do not replace the file with a
here-document.

Set the simple string values:

```bash
sudo sreview-config \
  --set=adminuser=dev@dev.dev \
  --set=adminpw=dev \
  --set=event=testevent \
  --set=inputglob='/srv/sreview/incoming/*/*/*' \
  --set=schedule_format=yaml \
  --set=file_timezone=UTC \
  --set=preview_exten=mp4 \
  --set=vid_prefix= \
  --set=pubdir=/srv/sreview/web/public \
  --set=outputdir=/srv/sreview/output \
  --set=script_output=/srv/sreview/script-output \
  --set=preroll_template=/srv/sreview/title.svg \
  --set=postroll_template=/srv/sreview/title.svg \
  --action=update
```

The empty `vid_prefix` makes the review page request previews from the web
service's own root; the web service serves `pubdir` there. If the intermediate
collection is served by another host, set `vid_prefix` to that HTTP(S) base
URL instead. It is only the URL prefix used in the page, not a proxy. See
[serving the intermediate collection](../reference/concepts/architecture.md#serving-the-intermediate-collection).

Set the structured values as JSON environment overrides. The
`state_actions` block skips the optional post-transcode stages so the sample
talk reaches `done`, just as the Docker lab does:

```bash
sudo env \
  SREVIEW_SCHEDULE_OPTIONS='{"url":"file:///srv/sreview/schedule.yaml"}' \
  SREVIEW_STATE_ACTIONS='{
    "cutting": "sreview-cut <%== $talkid %> > <%== $output_dir %>/cut.<%== $talkid %>.out 2> <%== $output_dir %>/cut.<%== $talkid %>.err",
    "generating_previews": "sreview-previews <%== $talkid %> > <%== $output_dir %>/preview.<%== $talkid %>.out 2> <%== $output_dir %>/preview.<%== $talkid %>.err",
    "transcoding": "sreview-transcode <%== $talkid %> > <%== $output_dir %>/trans.<%== $talkid %>.out 2> <%== $output_dir %>/trans.<%== $talkid %>.err",
    "fixuping": "sreview-skip <%== $talkid %>",
    "uploading": "sreview-skip <%== $talkid %>",
    "publishing": "sreview-skip <%== $talkid %>",
    "notification": "sreview-skip <%== $talkid %>",
    "notify_final": "sreview-skip <%== $talkid %>",
    "finalreview": "sreview-skip <%== $talkid %>",
    "announcing": "sreview-skip <%== $talkid %>",
    "transcribing": "sreview-skip <%== $talkid %>",
    "syncing": "sreview-skip <%== $talkid %>",
    "injecting": "sreview-inject -t <%== $talkid %>"
  }' \
  sreview-config --action=update
```

Check the package-generated secret:

```bash
sudo sreview-config --get=secret
```

Expected: a random value, not `_INSECURE_DEFAULT_REPLACE_ME_`. If it is still
the placeholder, generate one and update the configuration:

```bash
sudo sreview-config --set=secret="$(pwgen -s 40 -n 1)" --action=update
```

!!! warning "Lab only"

    This quickstart uses the package-generated `secret`, but the development
    administrator (`dev@dev.dev` / `dev`) and no TLS. Do not reuse these on a
    real event.

Initialize the database schema and the development administrator. The schema
may already exist from dbconfig-common; this second run is what creates the
configured administrator:

```bash
cd /srv/sreview
sudo -u sreview sreview-config --action=initdb
```

## 6. Start the web service

Restart the packaged service and check it:

```bash
sudo systemctl restart sreview-web
sudo systemctl status sreview-web --no-pager
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/
```

Expected: `200`. The Debian package runs the web interface on port 8080. The
packaged Apache configuration is separate; this quickstart uses the service
directly on 8080.

Do not start `sreview-dispatch.service` for this quickstart. Its packaged
unit expects a scheduler such as gridengine. Run the dispatcher manually
below.

## 7. Import the schedule and detect the recording

Run the commands as the `sreview` user so they use the same database role and
file permissions as the web service:

```bash
cd /srv/sreview
sudo -u sreview sreview-import
sudo -u sreview sreview-detect --verbose
```

Check the talk:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, title, state, progress from talks;"
```

Expected: **A quickstart talk** is in `waiting_for_files` with progress
`done`. Detection found the full recording; the dispatcher moves it to the
next state.

## 8. Cut, review, and transcode

Run the dispatcher in a terminal and stop it with Ctrl-C when the talk
reaches `preview`:

```bash
cd /srv/sreview
sudo -u sreview timeout 90 sreview-dispatch
```

If the timeout stops while the talk is still in `cutting` or
`generating_previews` with progress `done`, run the dispatcher again. A
`done` progress at a nonterminal state is normal; the next dispatcher loop
advances it.

Open the review page:

```bash
NONCE=$(sudo -u postgres psql -d sreview -Atc \
  "select nonce from talks where id=1")
echo "http://127.0.0.1:8080/r/$NONCE"
```

Follow the required first review round from
[chapter 7](../tutorial/07-review-web-ui.md): select **The video has
problems**, leave the start and end times OK, select **Audio channel 0**,
leave A/V sync OK, and submit.

Then re-cut the talk:

```bash
cd /srv/sreview
sudo -u sreview timeout 90 sreview-dispatch
```

Reload the review page, approve the new preview, and run the dispatcher again
for the transcode:

```bash
cd /srv/sreview
sudo -u sreview timeout 180 sreview-dispatch
```

If the second dispatcher run stops while the talk is still `transcoding`,
run it again. Check the state and the output:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, title, state, progress from talks;"

ls -lh /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.webm
curl -s http://127.0.0.1:8080/released
```

Expected: the talk is `done`, the output is a VP9/Opus WebM file, and
`/released` lists **A quickstart talk**.

## Common failures

### The web service fails with an OpenAPI schema error

You are probably using the Trixie `libjson-validator-perl` package without
the cache link. Create the link from section 2, or install JSON::Validator
from CPAN, then restart `sreview-web`.

### The web service returns 500 or cannot connect to the database

Check the service log:

```bash
sudo journalctl -u sreview-web -n 50 --no-pager
```

Confirm that PostgreSQL is running and the `sreview` database exists:

```bash
sudo -u postgres psql -d sreview -c 'select 1;'
```

### dbconfig-common did not create the database

If you answered No to dbconfig-common, or the prompt did not run, create the
database manually. This fallback uses peer authentication and then writes
the connection string through `sreview-config`, preserving the package
secret:

```bash
sudo -u postgres createuser sreview
sudo -u postgres createdb -O sreview sreview
sudo -u postgres psql -d sreview -c \
  'create extension if not exists pgcrypto;'
sudo sreview-config --set=dbistring='dbi:Pg:dbname=sreview' --action=update
sudo -u sreview sreview-config --action=initdb
```

If the `sreview` role already exists, skip `createuser`. If the database
already exists, skip `createdb`.

### Detection does not move the talk

Check `inputglob`, the filename, the room directory, and `file_timezone`.
The filename must match `parse_re`; the room directory must match the room
name. The sample uses `main/2026-06-01/13:00:00.mp4` and UTC.

### The dispatcher does nothing

The dispatcher processes talks with progress `waiting` in the configured
`event`, not `running` or `done`. Run it again after detection. The package
dispatcher service is not used by this quickstart.

### The review page has no video

Confirm that `pubdir` is `/srv/sreview/web/public` and the preview files
exist under that directory. This path uses an empty `vid_prefix` because the
web service serves that directory at its root. If previews are served by
another host, `vid_prefix` must be the HTTP(S) base URL of that server. Check
`/srv/sreview/script-output/preview.1.err` and see
[serving the intermediate collection](../reference/concepts/architecture.md#serving-the-intermediate-collection).

### The output is missing

Check that the second dispatcher run advanced `transcoding` to `done`, and
inspect `/srv/sreview/script-output/trans.1.err`. The output path is derived
from `outputdir`, `output_subdirs`, and the talk slug.

## Cleanup

This quickstart modifies the host. On a disposable VM, the following removes
the database, files, and packages; do not run it on a host whose database or
`/srv/sreview` you want to keep:

```bash
sudo systemctl stop sreview-web
sudo -u postgres dropdb sreview
sudo -u postgres dropuser sreview
sudo rm -rf /srv/sreview
sudo apt purge sreview-web sreview-master sreview-encoder sreview-detect
```

[^json-validator]: Debian bug
    [#1091856](https://bugs.debian.org/1091856) describes the missing
    OpenAPI 3.0 cache link in the Trixie package; bug
    [#964496](https://bugs.debian.org/964496) has the earlier cache-file
    licensing and symlink discussion. The Trixie `libjson-validator-perl`
    package (5.15+dfsg-1) ships only the v2.0 link; SReview's OpenAPI 3.0
    schema lookup then
    tries the retired `https://spec.openapis.org/oas/3.0/schema/2019-04-02`
    URL and the web interface fails with `Not Found`. The workaround is to add
    the missing v3.0 cache link:

    ```bash
    sudo ln -s /usr/share/openapi-specification/schemas/v3.0/schema.yaml \
      /usr/share/perl5/JSON/Validator/cache/a516498b60c53096b2ce2cd83ebe0abc
    ```

    This affects only the JSON::Validator packaged in Debian Trixie, not
    other Debian releases, other distributions, or JSON::Validator installed
    from CPAN. The quickstart uses the cache link in section 2; installing
    from CPAN is the alternative.

!!! note "Tested"

    This path was executed on 2026-12-06 with Debian 13 (Trixie) and SReview
    0.11.1-1 packages in a disposable container. The container used the
    cache-symlink workaround and ran the web interface directly; the systemd
    unit is the packaged equivalent. The container created the database with
    the manual fallback because the minimal image did not run
    dbconfig-common; the host instructions above use dbconfig-common. The
    talk reached `done`, the output probed as VP9/Opus, and `/released`
    returned the video entry.
