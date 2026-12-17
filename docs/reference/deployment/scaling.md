# Scaling and multiple hosts

**Audience:** administrators who need more throughput than a single machine
provides, or who want to split roles across hosts.

Media processing dominates SReview's resource use. Scaling the web interface
does not make transcodes faster; scaling encoders and storage does.

## Dispatcher scaling

Dispatcher concurrency depends on the operating mode and `query_limit`.

### Without an external scheduler

Run one dispatcher per CPU core on every host that performs work, and set:

```perl
$query_limit = 1;
```

Each dispatcher claims at most one job per loop and commits before running
the command. The claim is not currently atomic against other dispatcher
processes, so two instances can run the same state action.

!!! bug "Multiple dispatchers can claim the same talk"

    A waiting talk should be claimed by one dispatcher only. The current claim
    update and pending-talk selection do not enforce that.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/52)

Do not run more dispatchers than you have useful worker capacity.

For a tested systemd template that keeps the packaged unit as the first
instance, see
[Configure multiple dispatchers without a DRM](../../how-to/multiple-dispatchers.md).

### With an external scheduler

Run one dispatcher for the whole network and set:

```perl
$query_limit = 0;
```

The dispatcher submits jobs to Grid Engine, Kubernetes, Slurm, or another
scheduler. Capacity is controlled by the scheduler's queues, slots, or job
limits, not by the dispatcher count.

### Splitting work by state

A dispatcher only handles states that appear in `state_actions`. A state
omitted from the map is ignored, so hosts can specialise without a queue
system. For example, a transcode-only host can map only `transcoding`, while
another host handles cutting, preview generation, notification, and upload.

This works, but it is less flexible than a queue: a specialised host may sit
idle while another host has queued work of the wrong type, because jobs
cannot move between hosts. A queueing system lets any free worker pick up
the next job.

### Splitting work by flags

`dispatch_require_flags` and `dispatch_ignore_flags` let one dispatcher handle
a subset of talks. A common pattern is a normal dispatcher that ignores a
repair flag, plus a second dispatcher that requires it.

## Web scaling

Multiple `sreview-web` instances can run behind a reverse proxy. Sessions are
signed cookies, so any instance can serve any request; no sticky sessions or
shared session store are required.

Every web instance needs:

- the same `secret`;
- the same database;
- the same event;
- access to the same intermediate collection, or a separate media host/CDN
  referenced by `vid_prefix`;
- the same templates and configuration that affect rendered pages.

Put media files on shared storage or a separate media server. Proxying large
video files through every web worker adds CPU and bandwidth load without
improving review throughput.

## Encoder scaling

Encoder throughput is usually the limiting factor.

- Add worker hosts or CPU cores.
- Keep `workdir` on fast local storage.
- Use a scheduler queue with a sensible slot limit instead of overloading a
  host.
- Split short jobs (cutting, previews) from long jobs (transcoding, upload) so
  reviews are not blocked behind a multi-hour transcode.
- Keep enough network bandwidth for reading raw files and writing output.
- With object storage, account for download and upload time as well as CPU.

Each worker needs `sreview-encoder`, `sreview-common`, the same database, and
the same logical collections. The actual paths may differ, but relative names
must match.

## Database scaling

All components share one PostgreSQL database. It stores schedules, talks,
corrections, users, sessions, and progress.

### Connection count

The most common database scaling problem is running out of connections.
SReview can have hundreds of connections open across web workers,
dispatchers, periodic scripts, and short-lived jobs. PostgreSQL's default
`max_connections` of 100 is often too low.

Set `max_connections` to at least 500 on a busy installation. This is a
server-level setting that requires a PostgreSQL restart. Size
`shared_buffers` and `work_mem` for the higher connection count as well.

Typical errors are:

```text
FATAL: sorry, too many clients already
FATAL: remaining connection slots are reserved
```

Check the current usage with:

```sql
SELECT count(*), state FROM pg_stat_activity GROUP BY state;
```

Other sizing guidance:

- Size the database for the number of talks and comments, not for media.
- Keep the database off a host that is saturated by transcoding.
- Back it up independently of the media collections.
- Monitor slow queries, connection count, and table bloat as the event grows.

## Storage and network scaling

- Shared NFS or object storage lets workers run on separate hosts. For a
  tested NFS export and mount recipe, see
  [Configure shared NFS storage](../../how-to/nfs-storage.md).
- Local disks on each worker are fine for `workdir`, but not for the shared
  collections unless every host has the same data.
- Object-store listings can become a bottleneck for detection; keep buckets
  scoped.
- Serve intermediate media from a dedicated web server or CDN rather than
  through the application workers.
- Plan backup and restore capacity for the output collection separately.

## Detection and import

Detection and import are database- and I/O-oriented, not CPU-oriented.

- Run `sreview-detect` periodically on one host that can list the input
  collection.
- Avoid overlapping detection runs if a scan takes longer than the cron
  interval.
- Run `sreview-import` when the schedule changes, and avoid concurrent
  imports.
- Multiple detectors against the same input can duplicate work or race on
  raw-file records.

Geographically separate hosts are possible when the collections use S3 or
another remote backend. In that arrangement, run `sreview-detect` as close as
possible to the input collection's physical storage. Detection lists the
collection and probes media files, so WAN latency and transfer costs make a
distant detector slow and expensive.

## Topology examples

| Scale | Suggested layout |
|---|---|
| Small event | One host: database, web, dispatcher, encoder, detection. |
| Medium event | Database and web on one host; several encoder workers; shared NFS; one dispatcher per worker core. |
| Large event | Dedicated database; multiple web instances behind a proxy; scheduler with queues; dedicated storage or object store; separate detection host. |

These are starting points, not hard limits. Measure CPU, storage throughput,
database load, and queue wait time before adding hardware.

## Common failures

- **Transcodes are slow but the web interface is fast.** Add encoder capacity
  or split short and long queues; more web workers will not help.
- **Workers sit idle while talks wait.** Check dispatcher count,
  `query_limit`, scheduler slots, and whether the state has a
  `state_actions` entry. In a state-split layout, a host can be idle while
  work for another state is queued elsewhere.
- **The same job runs twice.** More than one dispatcher is claiming the same
  event without the intended scheduler mode, or a scheduler retried a job.
- **Web instances disagree or log users out.** Their `secret` values differ.
- **Review videos fail on some web instances.** The intermediate collection
  is not shared or `vid_prefix` points at the wrong host.
- **Database connection limits are reached.** Raise PostgreSQL
  `max_connections` to at least 500 and inspect `pg_stat_activity`. Reducing
  web workers or dispatchers is only a workaround.
- **Object-store costs grow unexpectedly.** Check listing frequency, egress,
  and retained intermediate objects.
- **Detection duplicates files.** Overlapping detection runs or inconsistent
  input roots.

## See also

- [Systemd services and cron](systemd.md)
- [Grid Engine](gridengine.md)
- [Kubernetes and OpenShift](kubernetes.md)
- [Storage layouts](storage-layouts.md)
- [Storage sizing](storage-sizing.md)
- [Reverse proxy](reverse-proxy.md)
- [State machine](../state-machine.md)
- [Configuration options](../configuration/all-options.md)
