# Monitoring and health checks

**Audience:** administrators who need to know that SReview is running, that
jobs are progressing, and that storage is not about to fill up.

SReview has no built-in Prometheus endpoint or metrics server. Monitoring is
built from HTTP checks, systemd/journal logs, database queries, and your
existing host and storage monitoring.

## Services

Check the long-running services:

```bash
systemctl status sreview-web sreview-dispatch
```

The packaged units do not declare `Restart=`, so an exited service stays
down until it is started again. Add a drop-in if automatic restart fits your
deployment.

The detection cron job logs through cron. Redirect or capture its output if
you need to alert on failures.

## Web health

A basic HTTP check is enough to catch a dead or wedged web service:

```bash
curl -fsS -o /dev/null -w '%{http_code}\n' https://review.example.org/
```

Also check a page that reads the database, for example:

```bash
curl -fsS https://review.example.org/released >/dev/null
```

`/released` returns `{}` when there is no data, so check for a successful HTTP
status, not for a non-empty body.

If the web service is behind a proxy, monitor the public URL, not only
`localhost:8080`.

## Dispatcher health

The dispatcher is healthy when it is running and when talks move between
states. A running process with no state changes is not enough.

Check that it is alive:

```bash
systemctl is-active sreview-dispatch
journalctl -u sreview-dispatch --since '1 hour ago'
```

The dispatcher prints a `Checking for new work` line every ten seconds and
logs each job it starts.

## Queue and state queries

Count talks by state and progress:

```sql
SELECT state, progress, count(*)
FROM talks
JOIN events ON events.id = talks.event
WHERE events.name = 'testevent'
GROUP BY state, progress
ORDER BY state, progress;
```

These counts are informational, not a health check. Early in an event most
talks are in `waiting_for_files`; later they move to `preview` and wait for
human reviewers. A talk can legitimately wait weeks for a reviewer, so age
alone is not a failure.

Talks stuck with progress `done` are an important indicator. The dispatcher
advances talks from `done` to the next state regardless of `state_actions`.
If many talks sit at `done` in a non-terminal state, there is probably no
dispatcher running, or the dispatcher is configured for another event.

```sql
SELECT id, title, state, progress
FROM talks
JOIN events ON events.id = talks.event
WHERE events.name = 'testevent'
  AND progress = 'done'
  AND state NOT IN ('done', 'broken', 'needs_work', 'lost', 'ignored', 'uninteresting')
ORDER BY id;
```

Look for failed jobs:

```sql
SELECT id, title, state, progress, comments
FROM talks
JOIN events ON events.id = talks.event
WHERE events.name = 'testevent'
  AND progress = 'failed'
ORDER BY id;
```

Look for publishing or removal stuck on an external condition:

```sql
SELECT id, title, state, progress
FROM talks
JOIN events ON events.id = talks.event
WHERE events.name = 'testevent'
  AND state IN ('publishing', 'removing')
ORDER BY id;
```

## Transcode progress

During transcoding, `perc`, `current_step`, and `total_steps` show progress:

```sql
SELECT id, title, perc, current_step, total_steps, progress
FROM talks
WHERE state = 'transcoding';
```

A talk that stays at the same percentage for much longer than a normal
transcode may be stuck on CPU, storage, or a failing encoder command.

## Job output

The default `state_actions` write stdout and stderr below `script_output`:

```text
<script_output>/cut.<talkid>.out
<script_output>/cut.<talkid>.err
<script_output>/preview.<talkid>.out
<script_output>/preview.<talkid>.err
<script_output>/trans.<talkid>.out
<script_output>/trans.<talkid>.err
```

Check these files for the failing talk. If you use a scheduler, its job logs
and the configured `-o`/`-e` paths hold the same information.

## Database health

Monitor:

- connection count;
- database size;
- slow queries;
- replication or WAL archive status, if used;
- backup success.

Connection count query:

```sql
SELECT count(*), state FROM pg_stat_activity GROUP BY state;
```

See [scaling](../deployment/scaling.md) for the connection-limit guidance.

## Storage health

Monitor free space and growth for:

- `inputglob` storage;
- `pubdir`;
- `outputdir`;
- PostgreSQL data;
- `workdir` on every worker;
- S3 bucket size, request count, and lifecycle deletions.

The intermediate collection usually grows fastest. Alert before it fills the
filesystem, not after jobs start failing.

## Recommended alerts

| Signal | Why |
|---|---|
| Web HTTP check fails | Users cannot review or browse. |
| Dispatcher not active | No state advances or jobs start. |
| `progress = 'failed'` appears | A job needs attention. |
| Talks stuck at progress `done` | The dispatcher is probably not running or not advancing the event. |
| Talks stuck in a transient state | Scheduler, storage, or command failure. |
| Database connections near the limit | Jobs and web requests start failing. |
| `pubdir` or `outputdir` low on space | Media jobs fail mid-write. |
| Detect cron not running | New recordings never appear. |
| Backups older than the policy | Recovery risk. |

## Metrics

There is no application metrics endpoint. Use:

- your HTTP monitor for the web service;
- systemd and process monitoring for the dispatcher;
- PostgreSQL exporters or queries for connection and state counts;
- node/filesystem exporters for disk;
- object-store metrics for S3.

If you need application-specific metrics, export them from SQL queries or
parse the dispatcher logs rather than expecting a built-in endpoint.

### Prometheus example from FOSDEM

FOSDEM's infrastructure repository contains a working example using the
external [`sql_exporter`](https://github.com/burningalchemist/sql_exporter):

- [`sreview.collector.yml`](https://github.com/FOSDEM/infrastructure/blob/master/ansible/playbooks/roles/encoder-master/files/sql_exporter/sreview.collector.yml)
  defines the queries;
- [`sql_exporter.yml.j2`](https://github.com/FOSDEM/infrastructure/blob/master/ansible/playbooks/roles/encoder-master/templates/sql_exporter.yml.j2)
  configures the PostgreSQL connection;
- [`prometheus.yml`](https://github.com/FOSDEM/infrastructure/blob/master/ansible/group_vars/event-prometheus-servers/prometheus.yml)
  scrapes the encoder master on port `9399` as the `reviews` job every 30
  seconds.

The example exports:

| Metric | Meaning |
|---|---|
| `talkstate` | Number of talks in each `talkstate` value, with a `state` label. |
| `video_released_seconds` | Total scheduled duration of talks in each state. |
| `video_encoded_seconds` | Total corrected duration of `done` talks. |

The collector's queries hardcode a specific event ID and correction property
IDs. Adapt them to your event and schema, preferably by joining property
names instead of relying on numeric IDs.

This is an external exporter configuration from a production deployment, not
a supported SReview interface. Treat metric names and queries as examples to
adapt.

## Common failures

- **The web service is up but review pages fail.** Check the database,
  `pubdir`, and `vid_prefix`, not only the HTTP status.
- **The dispatcher runs but nothing advances.** Check the event name,
  `progress`, `state_actions` for pending states, and the scheduler. Talks
  with progress `done` should advance regardless of `state_actions`.
- **Jobs fail silently.** Look in `script_output` and the scheduler logs;
  command exit status handling varies by script.
- **`publishing` or `removing` never finishes.** Check
  `published_headers`, `eventurl_format`, and the published URL.
- **The database is near its connection limit.** Raise
  `max_connections` and inspect `pg_stat_activity`.
- **Disk fills during an event.** Check intermediate retention, cleanup, and
  `workdir` space.
- **New recordings are missing.** Check the detection cron, input mounts, and
  `sreview-detect` output.

## See also

- [Recover from a failed transcode](../../how-to/recover-failed-transcode.md)
- [Systemd services and cron](../deployment/systemd.md)
- [Scaling and multiple hosts](../deployment/scaling.md)
- [Storage layouts](../deployment/storage-layouts.md)
- [Backup and restore](backup-restore.md)
- [State machine](../state-machine.md)
