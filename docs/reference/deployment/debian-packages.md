# Debian packages

**Audience:** administrators who install SReview from Debian packages or build
their own packages from the source tree.

The source package builds five binary packages. They are designed to be
installed together on a small installation, or split across a master host,
one or more web hosts, and encoder workers.

## Package overview

| Package | Purpose | Typical host |
|---|---|---|
| `sreview-common` | Shared Perl modules, `sreview-config`, `sreview-user`, configuration directory. | Every host. |
| `sreview-detect` | `sreview-detect`, `sreview-import`, and the schedule parsers. | The host that sees the raw input collection. |
| `sreview-encoder` | Cutting, preview, transcode, upload, notification, and injection scripts. | Encoder workers. |
| `sreview-master` | `sreview-dispatch`, `sreview-reply`, and database setup. | One master host. |
| `sreview-web` | Web application, API, templates, public assets, and Apache example. | One or more web hosts. |

`postgresql` is recommended by `sreview-master`, not pulled in as a hard
dependency. Install it separately if the master host runs the database.

## Package contents

### sreview-common

- `/usr/bin/sreview-config`
- `/usr/bin/sreview-user`
- Perl modules under `/usr/share/perl5/SReview`, including configuration,
  talk, database, files, templates, and credits modules
- man pages for the common modules and commands
- `/etc/sreview` configuration directory
- the `sreview` system user and group

The package depends on `ffmpeg`, `inkscape`, `libmedia-convert-perl`,
Mojolicious, Moose, DateTime, PostgreSQL support, and related Perl modules.

### sreview-detect

- `/usr/bin/sreview-detect`
- `/usr/bin/sreview-import`
- `SReview::Schedule` parsers
- a cron job running `sreview-detect` every 30 minutes as the `sreview` user

### sreview-encoder

- `sreview-autoreview`
- `sreview-copy`
- `sreview-cut`
- `sreview-inject` and `sreview-inject-job`
- `sreview-notify`
- `sreview-notranscode`
- `sreview-previews`
- `sreview-skip`
- `sreview-titles`
- `sreview-transcode`
- `sreview-transcribe`
- `sreview-upload`

The package recommends `gridengine-exec`. Install it on hosts that run
encoder jobs under Grid Engine.

### sreview-master

- `/usr/bin/sreview-dispatch`
- `/usr/bin/sreview-reply`
- `SReview::Dispatch`
- a dbconfig-common PostgreSQL install script
- a systemd unit for `sreview-dispatch`

The package recommends `postgresql`, `postgresql-contrib`, `rsync`, and
`sreview-detect`.

### sreview-web

- `/usr/bin/sreview-web`
- the web application, controllers, and API modules
- templates and public assets under `/usr/share/sreview`
- an Apache site configuration that proxies the application
- a systemd unit for the Hypnotoad web service

The package depends on Bootstrap, Vue, jQuery, Font Awesome, `pwgen`, and
`libcryptx-perl`, and recommends an HTTP server.

## Services

### sreview-web.service

The web unit runs:

```text
hypnotoad -f /usr/bin/sreview-web
```

It runs as the `sreview` user and group, creates `/run/sreview`, and uses
`/var/run/sreview/sreview-web.pid` as its PID file.

The web package's post-installation script generates a 40-character session
secret with `pwgen` and writes it through `sreview-config`.

### sreview-dispatch.service

The dispatch unit runs `/usr/bin/sreview-dispatch` as the `sreview` user. It
declares hard requirements on:

```text
postgresql.service
gridengine-master.service
```

The Grid Engine requirement is part of the packaged unit. A host that does
not run Grid Engine must adjust or replace the unit before starting the
service.

## Database setup

`sreview-master` integrates with dbconfig-common. During installation it:

1. reads the dbconfig-common PostgreSQL settings;
2. creates the `pgcrypto` and `plpgsql` extensions;
3. writes `dbistring` through `sreview-config`;
4. runs `sreview-config --action=initdb`.

If the dbconfig-common database type is set to `none`, the installation skips
database setup and expects the administrator to do it manually.

## User and configuration

`sreview-common` creates a system user and group named `sreview` with home
directory `/var/lib/sreview` if it does not exist.

The configuration directory is `/etc/sreview`. The packaged Apache example is
installed under `/etc/apache2/sites-available/sreview-web.conf`; it serves the
public assets and proxies the application from `localhost:8080`. Replace the
example hostname and TLS certificate paths before enabling it.

## Installing on one host

A small installation installs `sreview-detect`, `sreview-master`,
`sreview-encoder`, and `sreview-web` on the same machine, with PostgreSQL
available locally. That creates the user, configures the database, starts the
web service, and installs the detection cron job.

See [Install SReview on a single host](../../how-to/install-single-host.md) for the guided single-host setup.

## Common failures

- **`sreview-dispatch` does not start.** The packaged unit requires
  `gridengine-master.service`. Adjust the unit if Grid Engine is not in use.
- **The web service does not start.** Check that `secret` is set and that the
  `sreview` user can write `/run/sreview`.
- **Database initialization was skipped.** dbconfig-common was set to `none`;
  create the database, extensions, and `dbistring` manually.
- **Detection does not run.** Check the cron job in the `sreview-detect`
  package and whether `/usr/bin/sreview-detect` is executable.
- **The Apache example does not work.** Replace `sreview.example.com`, set the
  TLS certificate paths, and confirm that the proxy target is
  `http://localhost:8080/`.
- **A package is missing on a worker.** Install `sreview-encoder` and
  `sreview-common` on every encoder host, with a synchronized
  `/etc/sreview/config.pm`.
- **The initial administrator is missing.** Use `sreview-user` or
  `/admin/system/adduser`, or set `adminuser` and `adminpw` before
  initializing the database.

## See also

- [Single-host installation](../../how-to/install-single-host.md)
- [Configuration sources and precedence](../configuration/index.md)
- [Web routes](../web-ui/routes.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 2: Set up a lab](../../tutorial/02-lab-setup.md)
