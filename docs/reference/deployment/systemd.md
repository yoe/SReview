# Systemd services and cron

**Audience:** administrators who run the SReview services or schedule its
periodic commands.

The Debian packages ship two systemd units and one cron job. The dispatcher
also has two operating modes that change how many copies should run.

## Packaged units

| Unit | Runs | User |
|---|---|---|
| `sreview-web.service` | `hypnotoad -f /usr/bin/sreview-web` | `sreview` |
| `sreview-dispatch.service` | `/usr/bin/sreview-dispatch` | `sreview` |

The web unit creates `/run/sreview` and uses
`/var/run/sreview/sreview-web.pid`.

The dispatch unit declares:

```text
Requires=postgresql.service
Requires=gridengine-master.service
```

A host without Grid Engine must install `gridengine-master` before the service
can start. The package is a unit dependency even when SReview does not use a
scheduler. See [Configure systemd services and cron](../../how-to/systemd-cron.md).

The `sreview-detect` package installs this cron job:

```cron
*/30 * * * * sreview [ -x /usr/bin/sreview-detect ] && /usr/bin/sreview-detect
```

It runs detection every 30 minutes as the `sreview` user.

## Dispatcher modes

`sreview-dispatch` polls the database every ten seconds. It has two supported
deployment modes.

### Without an external scheduler

This is the default mode. Run one dispatcher per CPU core on every host that
performs work, and keep the default `$query_limit = 1`:

```perl
$query_limit = 1;
```

Each dispatcher claims at most one job per loop, leaving work for the others.
The dispatcher releases its database lock before running the state command so
the worker can proceed. For the systemd units, see
[Configure multiple dispatchers without a DRM](../../how-to/multiple-dispatchers.md).

### With an external scheduler

For Grid Engine, Slurm, PBS, Torque, or a similar scheduler, run a single
dispatcher for the whole network and set:

```perl
$query_limit = 0;
```

The dispatcher submits the configured `state_actions` commands to the
scheduler instead of running the media jobs itself.

## Dispatcher behaviour

For every loop, the dispatcher:

1. advances talks whose progress is `done` to the next state;
2. selects pending talks for states present in `state_actions`;
3. renders the state command and runs or submits it;
4. completes `publishing` and `removing` talks when the published URL
   condition is satisfied;
5. commits and sleeps for ten seconds.

A state absent from `state_actions` is ignored. This allows splitting work
between hosts or intentionally skipping a stage.

`dispatch_require_flags` and `dispatch_ignore_flags` select talks by flags.
They are useful for running a separate repair dispatcher on a subset of
talks.

## Publishing checks

When `published_headers` and `eventurl_format` are both set, the dispatcher
polls the talk's event URL while it is in `publishing` or `removing`. It
advances the talk when the configured status code and headers match, or when
a removal makes them stop matching.

Without those two settings, `publishing` and `removing` complete
automatically.

## Schedule import

`sreview-import` is not installed as a cron job. Run it whenever the upstream
schedule changes, for example:

```cron
0 6 * * * sreview /usr/bin/sreview-import
```

It is safe to run repeatedly: talks still in `waiting_for_files` that
disappear from the schedule are marked `ignored`, and return to
`waiting_for_files` if they reappear. See
[schedule formats](../schedule/index.md).

## Logging and supervision

The packaged units do not redirect output, so the journal captures dispatcher
and web-service output:

```bash
journalctl -u sreview-dispatch
journalctl -u sreview-web
```

The dispatcher writes per-job stdout and stderr to the files named in the
default `state_actions` commands, below `script_output`.

Neither packaged unit declares `Restart=`. If a service exits, start it again
with `systemctl start`; add a drop-in if you want automatic restarts.

## Configuration

| Option | Effect |
|---|---|
| `state_actions` | States this dispatcher handles and the commands to run. |
| `query_limit` | Jobs per loop: `1` without a scheduler, `0` with one. |
| `dispatch_require_flags`, `dispatch_ignore_flags` | Select talks by flags. |
| `event` | Event handled by this instance. |
| `script_output` | Directory for per-job output files. |
| `published_headers`, `eventurl_format` | Published-URL completion checks. |
| `web_pid_file` | PID file for the Hypnotoad service. |
| `dbistring` | Database connection. |

## Common failures

- **`sreview-dispatch` does not start.** The packaged unit requires
  `gridengine-master.service`; install `gridengine-master` if it is missing.
- **The dispatcher does nothing.** No state in `state_actions` matches the
  pending talks, the event name is wrong, or the talks are not at progress
  `waiting`.
- **Jobs run more than once.** More than one dispatcher is claiming the same
  event, or `query_limit` is wrong for the mode.
- **A stage never advances.** It has no `state_actions` entry, or an external
  scheduler did not run the submitted command.
- **`publishing` or `removing` hangs.** Check `published_headers`,
  `eventurl_format`, and the published URL.
- **Recordings are not detected.** Check the `sreview-detect` cron job, the
  input collection, and `sreview-detect` output.
- **The web service does not start.** Check `secret`, `/run/sreview`, and the
  `sreview` user.
- **Logs are missing.** Use `journalctl` for the units and check
  `script_output` for per-job files.

## See also

- [`sreview-dispatch`](../cli/sreview-dispatch.md)
- [`sreview-detect`](../cli/sreview-detect.md)
- [`sreview-import`](../cli/sreview-import.md)
- [Debian packages](debian-packages.md)
- [State machine](../state-machine.md)
- [Configuration options](../configuration/all-options.md)
