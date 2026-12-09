# Configure systemd services and cron

**Goal:** make SReview’s web and dispatch services persistent and schedule
detection and schedule import.

**Audience:** Debian system administrators.

## When to use this

Use this after a Debian package installation when the web interface and
dispatcher should start at boot.

The packaged `sreview-web.service` is ready to use. The packaged
`sreview-dispatch.service` declares `Requires=gridengine-master.service`, so
install the `gridengine-master` package even on a host that does not use a
scheduler.

## Prerequisites

- SReview installed from Debian packages.
- Root or sudo access.
- PostgreSQL running.
- A decision whether this host uses an external scheduler.

## Steps

### 1. Enable the web service

```bash
sudo systemctl enable --now sreview-web
systemctl is-active sreview-web
```

### 2. Choose the dispatcher mode

If the host uses Grid Engine or another external scheduler, keep the packaged
dispatcher unit and configure that scheduler. The rest of this recipe covers
a host without an external scheduler.

### 3. Install Grid Engine and start the dispatcher

The packaged unit declares `Requires=gridengine-master.service`. Install the
package so the unit exists, even when SReview runs its jobs locally:

```bash
sudo apt install -y gridengine-master
systemctl is-active gridengine-master
```

The package installs and enables `gridengine-master.service`. The dispatcher
requires that service, so systemd starts it if it is not already running.
SReview does not submit jobs to it in no-scheduler mode; the service only
satisfies the unit requirement.

Start the packaged dispatcher:

```bash
sudo systemctl enable --now sreview-dispatch
systemctl is-active sreview-dispatch
```

The packaged default for `query_limit` is `1`, which is the no-scheduler
setting, so no configuration change is needed unless your `config.pm`
overrides it.

If your configuration sets `query_limit` to another value, set it back to `1`:

```bash
sudo sreview-config --set=query_limit=1 --action=update
```

That command rewrites the whole file and removes custom comments; edit
`/etc/sreview/config.pm` directly if you have local comments to keep.

The packaged unit is a single dispatcher instance. For one dispatcher per
worker core without a scheduler, see
[Configure multiple dispatchers without a DRM](multiple-dispatchers.md). With
an external scheduler, keep `query_limit=0` and one dispatcher.

### 4. Make sure cron is installed

The `sreview-detect` package installs `/etc/cron.d/sreview-detect`, but the
cron daemon is not a dependency of that package. Install and enable it:

```bash
sudo apt install -y --no-install-recommends cron
sudo systemctl enable --now cron
systemctl is-active cron
```

Check the packaged detection job:

```bash
cat /etc/cron.d/sreview-detect
```

It runs:

```cron
*/30 * * * * sreview [ -x /usr/bin/sreview-detect ] && /usr/bin/sreview-detect
```

### 5. Schedule schedule imports

Create `/etc/cron.d/sreview-import`:

```cron
0 6 * * * sreview /usr/bin/sreview-import >/var/log/sreview-import.log 2>&1
```

Adjust the time to match when the upstream schedule changes. Importing is
idempotent for unchanged talks.

The log file grows; add it to logrotate if you keep it.

## Verify

```bash
systemctl is-enabled sreview-web sreview-dispatch
systemctl is-active sreview-web sreview-dispatch cron
systemctl status sreview-dispatch --no-pager
sreview-config --get=query_limit
sudo journalctl -u sreview-web -u sreview-dispatch --since '10 minutes ago'
```

`sreview-config --get=query_limit` should print `1`.

Run one detection and import by hand:

```bash
sudo sreview-detect --verbose
sudo sreview-import
```

Check that `/etc/cron.d/sreview-detect` and `/etc/cron.d/sreview-import` exist
and are readable by cron.

## Roll back

```bash
sudo systemctl disable --now sreview-dispatch
sudo rm /etc/cron.d/sreview-import
```

Keep `gridengine-master` installed while the dispatcher unit is enabled. If
you remove the package, the packaged unit can no longer start. Remove the
`cron` package only if nothing else on the host needs it.

## Notes

- The packaged dispatcher requires `gridengine-master.service`; install
  `gridengine-master` even in no-scheduler mode.
- The Grid Engine master runs as a system service but is not used for job
  submission when `query_limit=1`.
- `query_limit=1` is the packaged default and is correct for no-scheduler
  mode; use `0` with an external scheduler.
- The dispatcher does not check command exit status. Failed jobs remain
  `scheduled` or `running`; monitor progress.
- Neither packaged unit declares `Restart=`; add a drop-in if you want
  automatic restarts.
- Tested on Debian 13 (Trixie) with SReview 0.11.1-1 on 2026-12-09:
  `gridengine-master` was installed and active, the packaged dispatcher
  started without using a scheduler, `cron` was installed and active, and the
  detection and import cron files were present. Cron execution at the
  scheduled time was not waited for.

## Related

- [Single-host installation](install-single-host.md)
- [Set up a Grid Engine DRM](gridengine-drm.md)
- [Systemd services and cron reference](../reference/deployment/systemd.md)
- [Dispatch and scheduling configuration](../reference/configuration/dispatch-and-scheduling.md)
- [Monitoring and health checks](../reference/operations/monitoring.md)
