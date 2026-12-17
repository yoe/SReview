# Configure multiple dispatchers without a DRM

**Goal:** run one `sreview-dispatch` process per CPU core without using a
Distributed Resource Manager.

**Audience:** System administrators.

## When to use this

Use this when a host runs media jobs locally and one dispatcher cannot keep
the CPU cores busy. A dispatcher runs the command for a state synchronously,
so a long transcode blocks that dispatcher until the command returns. Several
instances let other talks make progress in parallel.

For a scheduler-based deployment, see
[Set up a Grid Engine DRM](gridengine-drm.md). For a single dispatcher, see
[Configure systemd services and cron](systemd-cron.md).

## Prerequisites

- SReview installed from Debian packages.
- PostgreSQL running and the web service configured.
- A decision on how many dispatchers the host should run. Start with the
  number of CPU cores that are available for media work, not the total core
  count if the host also runs the database or web interface.
- The `sreview` user and the configured `script_output` directory writable on
  this host.

## Steps

### 1. Keep the no-scheduler dispatcher settings

The dispatcher must claim at most one job per loop. Leave the default
`query_limit` at `1`:

```bash
sreview-config --get=query_limit
```

It should print `1`. If it prints `0`, set it back to `1` in
`/etc/sreview/config.pm` or with:

```bash
sudo sreview-config --set=query_limit=1 --action=update
```

`query_limit=0` means no limit and is intended for a single dispatcher that
submits to an external scheduler.

Make sure `state_actions` contains local commands, not `qsub` or another
scheduler submission. The packaged defaults run the `sreview-*` commands
locally.

### 2. Start the packaged dispatcher

The packaged `sreview-dispatch.service` is the first instance:

```bash
sudo systemctl enable --now sreview-dispatch
systemctl is-active sreview-dispatch
```

The packaged unit declares a hard requirement on
`gridengine-master.service`. If Grid Engine is not installed, either install
`gridengine-master` as described in
[Configure systemd services and cron](systemd-cron.md), or use the
template-only alternative in the notes below.

### 3. Add a template for extra instances

Create `/etc/systemd/system/sreview-dispatch@.service`:

```ini
[Unit]
Description=SReview dispatch instance %i
After=postgresql.service
Requires=postgresql.service

[Service]
User=sreview
Group=sreview
ExecStart=/usr/bin/sreview-dispatch
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

Reload systemd and start one extra instance per additional core. The
packaged unit counts as instance 1, so a four-core host needs instances 2, 3,
and 4:

```bash
sudo systemctl daemon-reload
for i in $(seq 2 "$(nproc)"); do
  sudo systemctl enable --now "sreview-dispatch@$i"
done
```

`seq 2 1` produces no output on a single-core host, so the loop is harmless
there.

### 4. Repeat on other worker hosts

On every host that runs media jobs, create the same template and start the
same number of instances. Each host needs its own `/etc/sreview/config.pm`,
database access, and shared collections; see
[Configure shared NFS storage](nfs-storage.md) for a tested layout. If a host
should handle only some states, omit the other states from its
`state_actions`; a state absent from the map is ignored by that host's
dispatchers.

## Verify

Check the packaged instance and each extra instance:

```bash
systemctl is-active sreview-dispatch
for i in $(seq 2 "$(nproc)"); do
  systemctl is-active "sreview-dispatch@$i"
done
pgrep -af sreview-dispatch
```

On a two-core host there should be two `sreview-dispatch` processes; on a
four-core host, four. The journal shows each instance starting independently:

```bash
sudo journalctl -u sreview-dispatch -u 'sreview-dispatch@*' -f
```

The journal lines look like:

```text
==> Checking for new work...
Starting job for event ... in state ...
```

Each dispatcher claims at most one job per loop. Claims are not currently
coordinated atomically, so two dispatchers can select the same waiting talk
and both run its state action. When several talks are waiting, inspect the
journal for duplicate `Starting job` lines for the same talk.

!!! bug "Multiple dispatchers can claim the same talk"

    A waiting talk should be claimed by one dispatcher only. The current claim
    update and pending-talk selection do not enforce that.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/52)

Do not start more instances than the host has useful CPU capacity; extra
dispatchers add database polling and memory use without increasing throughput.

## Roll back

Disable and remove the extra instances, then remove the template:

```bash
for i in $(seq 2 "$(nproc)"); do
  sudo systemctl disable --now "sreview-dispatch@$i"
done
sudo rm /etc/systemd/system/sreview-dispatch@.service
sudo systemctl daemon-reload
```

The packaged `sreview-dispatch.service` remains enabled and continues as the
single dispatcher.

## Notes

- The packaged unit is instance 1. The template instances are additional;
  they do not replace it.
- `query_limit=1` is required for this mode. With `0`, one dispatcher can
  claim every pending job.
- The template has no Grid Engine dependency. To run without using Grid
  Engine, disable the packaged unit and enable `sreview-dispatch@1` through
  `sreview-dispatch@N` instead. This template-only mode was exercised on a
  host with Grid Engine installed but not used; it was not tested on a host
  without the package.
- The dispatchers all use the same `/etc/sreview/config.pm` and the same
  event. Use `dispatch_require_flags` and `dispatch_ignore_flags` if you need
  a separate repair dispatcher; see
  [Dispatch and scheduling configuration](../reference/configuration/dispatch-and-scheduling.md).
- A dispatcher runs its state command synchronously. One long transcode can
  occupy an instance for hours, which is why one instance per core is a
  starting point rather than a hard rule.
- Tested on Debian 13 with SReview 0.11.1-1 on a two-core VM. The packaged
  dispatcher and one template instance ran as separate processes, claimed
  different waiting talks, and the talks both reached progress `scheduled`.
  The template-only mode with `sreview-dispatch@1` and `@2` was also
  exercised. The template was then removed and the packaged unit restored.

## Related

- [Configure systemd services and cron](systemd-cron.md)
- [Set up a Grid Engine DRM](gridengine-drm.md)
- [Scaling and multiple hosts](../reference/deployment/scaling.md)
- [Systemd services and cron reference](../reference/deployment/systemd.md)
- [Dispatch and scheduling configuration](../reference/configuration/dispatch-and-scheduling.md)
