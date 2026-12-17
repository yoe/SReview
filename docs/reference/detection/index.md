# Detection and filename conventions

**Audience:** administrators who configure the SReview input collection and
run `sreview-detect`.

`sreview-detect` turns raw media files into `raw_files` records. It reads
each file's path, extracts the room and date/time arguments, probes new or
changed files for their duration, and updates the progress of talks that are
still waiting for media. It does not change talk states; the dispatcher does
that.

## What detection does

For each file in the input collection:

1. Skip entries that are collections.
2. Match the file's URL against `parse_re`.
3. Require the `room` capture; `stream` defaults to the empty string.
4. If the file is new, probe its duration and build its start time.
5. Insert a new `raw_files` row.
6. If the file is already known and its modification time changed, probe
   the duration again and update its end time and modification time.
7. After all files, update `talks.progress` for talks in
   `waiting_for_files`.

A file that does not match `parse_re` is ignored. A zero-byte file that
matches the pattern currently aborts the run and rolls back the transaction,
including valid files processed earlier. Such a file is usually still being
written; the next scheduled run detects it once the recording is complete.
If the recording was aborted and the file stays empty, every run aborts and
rolls back until the file is removed. A file whose duration probe fails after
the asset is constructed is skipped and retried on the next run.

!!! note "Skipping an unprobeable file is planned"

    Detection should skip a file whose asset cannot be constructed, report it,
    and commit the valid files from the same run. The empty file would then be
    retried on the next run.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/53)

## Configuration

| Option | Default | Effect in detection |
|---|---|---|
| `inputglob` | `/srv/sreview/incoming/*/*/*` | Glob for the input collection. Detection scans this collection. |
| `accessmethods` | `{"input": "direct"}` | Selects the input collection's access method. |
| `parse_re` | see below | Named captures for room, stream, and `DateTime` arguments. `room` and `stream` are consumed by detection; the remaining captures go to `DateTime->new`. |
| `file_timezone` | `local` | Timezone passed to `DateTime->new` as `time_zone` when `starttime_source = parse_re`. |
| `starttime_source` | `parse_re` | `parse_re` uses filename captures; `attribute` uses the media file's creation time. |
| `canonical_duration` | `undef` | Optional duration passed to `Media::Convert::Asset` while probing. |
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |

These are ordinary configuration options; see
[Configuration sources and precedence](../configuration/index.md) and the
[configuration options](../configuration/all-options.md) for how to set
them.

!!! note "`inputglob` is backend-specific"

    For `direct`, `SFTP`, `HTTP`, and `HTTP::nginx::JSON`, SReview uses the
    text before the first `*` as the collection root. For S3, configure
    `inputglob` as the bucket name; S3 does not expand globs and object keys
    are the relative names. Hosts using different implementations must derive
    the same relative names. See
    [how inputglob becomes the collection root](../files/index.md#how-inputglob-becomes-the-collection-root).

## The default filename pattern

The default `parse_re` is:

```text
.*/(?<room>[^/]+)(?<stream>(-[^/-]+)?)/(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})/(?<hour>\d{2}):(?<minute>\d{2}):(?<second>\d{2})
```

With the default `inputglob`, a file such as:

```text
/srv/sreview/incoming/main/2026-06-01/13:15:10.mp4
```

provides these captures:

| Capture | Value | Meaning |
|---|---|---|
| `room` | `main` | Room directory. It must match a room's `name` or `altname`. |
| `stream` | empty string | Optional stream name. |
| `year` | `2026` | Recording year. |
| `month` | `06` | Recording month. |
| `day` | `01` | Recording day. |
| `hour` | `13` | Recording hour. |
| `minute` | `15` | Recording minute. |
| `second` | `10` | Recording second. |

`room` is required. `sreview-detect` resolves it against `rooms.altname` and
`rooms.name` when it inserts the raw file, so the room must already exist
in the schedule or the admin interface.

`year` is required when the start time comes from the filename. Any other
date or time field that the pattern omits uses the `DateTime->new` default:
`month` and `day` default to 1, while `hour`, `minute`, `second`, and
`nanosecond` default to 0.

### Streams

A room can produce more than one recording of the same talk. A
multi-camera setup, for example, might record:

- a mixed programme that combines the camera feeds and a screen capture
  into one usable recording;
- each individual camera feed;
- the screen capture on its own.

In that example, the mixed programme is the recording with the empty stream
value; it is the default. The other recordings are alternate streams, each
with its own `stream` value, such as `camera1`, `camera2`, or `screen`.

Detection stores each recording as a separate raw file. The `raw_talks` view
matches a talk's `active_stream` against the raw file's `stream`, so only
the selected stream contributes to the talk. A talk's active stream is
empty by default, which selects the recording with the empty stream value.

To make this work:

1. Record the default programme (the mixed programme here) without a stream
   suffix and the alternates with a suffix that identifies the stream.
2. Configure `parse_re` to capture that suffix as `stream`.
3. Leave the talk's active stream empty to use the default recording (the
   mixed programme in this example).
4. If the default recording is unusable, set the talk's **Active stream**
   to an alternate stream in the overview edit dialog. A talk that has
   already been cut must be cut again to use the new stream.

The default `parse_re` does not capture a stream suffix separately: its
`room` capture is greedy, so `main-camera1` becomes room `main-camera1`
with an empty stream. Use a `parse_re` such as:

```text
.*/(?<room>[^/-]+)(?:-(?<stream>[^/]+))?/(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})/(?<hour>\d{2}):(?<minute>\d{2}):(?<second>\d{2})
```

The pattern matches the full file URL, which includes the input
collection's base path. These paths show the relevant suffix:

| Path suffix | `room` | `stream` |
|---|---|---|
| `main/2026-06-01/13:00:00.mp4` | `main` | empty |
| `main-camera1/2026-06-01/13:00:00.mp4` | `main` | `camera1` |
| `main-camera2/2026-06-01/13:00:00.mp4` | `main` | `camera2` |
| `main-screen/2026-06-01/13:00:00.mp4` | `main` | `screen` |

The **Active stream** field is part of the talk edit dialog on the overview
page. It is stored as the talk's `active_stream` and determines which raw
files the cut uses.

## Start time

For a new raw file with `starttime_source = parse_re`, SReview copies all
named captures from the match, removes the `room` and `stream` captures,
and passes everything else to `DateTime->new` together with
`time_zone => file_timezone`. Nothing else is removed. The result becomes
the raw file's `starttime`.

Because the remaining captures are passed through unchanged, a custom
`parse_re` can capture any argument that `DateTime->new` accepts. Besides
`year`, `month`, `day`, `hour`, `minute`, and `second`, this includes
`nanosecond` and `locale`. `year` is required; the other date and time
fields have their normal `DateTime` defaults. A captured `time_zone` is
overridden by `file_timezone`, because the code supplies `time_zone` after
the captures. `formatter` is accepted by `DateTime->new` but expects an
object or class with a `format_datetime` method, so a plain regex capture
is not useful for it. The [DateTime documentation](https://metacpan.org/pod/DateTime)
lists the exact constructor arguments and their defaults.

For a new raw file with `starttime_source = attribute`, SReview uses the
media file's `creation_time` instead. `file_timezone` does not affect that
path.

A wrong `file_timezone` places the raw file at the wrong time. If the wrong
time no longer overlaps the talk, detection cannot associate the file with
that talk.

## New files and re-probing

Detection matches existing raw files by relative filename and the `input`
collection.

- A new file is probed and inserted with its start time, end time, stream,
  and modification time.
- An existing file with the same modification time is left alone.
- An existing file whose modification time changed is probed again. Its
  `endtime` and `mtime` are updated; its start time, room, and stream are
  not.

This makes detection safe to run while a recording is still being written:
the file is re-probed as it grows. Re-running detection without changing
files does not create duplicate `raw_files` rows.

`--process-max=N` limits the number of files processed in one run. Zero
means no limit.

## Overlap and talk progress

The `raw_talks` view joins raw files to talks by room, stream, and time
overlap. For each raw file it computes the overlapping interval; `raw_total`
is the sum of those overlaps for the talk.

Detection updates progress for talks in `waiting_for_files`:

- `running` when at least one raw file overlaps the talk.
- `done` when the total overlap is at least the scheduled talk length minus
  five seconds, and the talk ended more than 20 minutes ago.

The five-second tolerance is for timestamp rounding. It does not compensate
for missing or truncated recordings. A talk with partial coverage stays in
`waiting_for_files` with progress `running` until an administrator moves it
on or more media arrives.

`--day-finished` promotes every waiting talk that has progress between
`waiting` and `done` to `done`. Use it for the last talk of a day when the
recording stopped before the scheduled end. It affects all partial talks,
not just the final one.

Detection sets progress, not state. The dispatcher moves the talk out of
`waiting_for_files`; see the [state machine](../state-machine.md).

Multiple raw files contribute their own overlaps to the same talk. Gaps
between files are not counted, because no raw file covers them. Missing
media produces no overlap and leaves the talk waiting.

## sreview-detect options

| Option | Effect |
|---|---|
| `--verbose` | Print each file and whether it matched, was new, or was known. Defaults on when run inside Kubernetes (as indicated by the presence of the `KUBERNETES_PORT` environment variable). |
| `--day-finished` | Promote all waiting talks with partial content to progress `done`. |
| `--process-max=N` | Process at most N files in this run; 0 means no limit. |
| `--help` | Show help. |

## Common failures

- **No files are detected.** Check that the file is under `inputglob`, the
  path matches `parse_re`, the room exists, and the file is readable through
  the configured input access method.
- **The file is found but not associated with a talk.** Check the room, the
  stream, and the timezone. For a multi-stream room, the talk's
  `active_stream` must match the raw file's `stream`.
- **The start time is wrong.** Check `file_timezone` when using
  `starttime_source = parse_re`, or the media file's creation time when
  using `attribute`.
- **A talk stays in `waiting_for_files`.** Progress `waiting` means no
  overlap; `running` means partial overlap. Check the room, date, time, and
  timezone. Use `--day-finished` only when the recording genuinely stopped
  early.
- **The expected file count does not change on a re-run.** Detection only
  re-probes a known file when its modification time changes.
- **A room directory is captured as the whole room name.** The default
  `parse_re` treats `room-stream` as one room name. Use a custom `parse_re`
  if you need separate stream values.

## See also

- [Configure filename detection](../../how-to/filename-detection.md)
- [Fix timezone or start-time mismatches](../../how-to/timezone-mismatch.md)
- [Tutorial chapter 5: Add recordings and run detection](../../tutorial/05-recordings-detection.md)
- [Tutorial chapter 6: Cutting and previews](../../tutorial/06-cutting-previews.md)
- [`sreview-detect`](../cli/sreview-detect.md)
- [`sreview-dispatch`](../cli/sreview-dispatch.md)
- [Configuration sources and precedence](../configuration/index.md)
- [Configuration options](../configuration/all-options.md)
- [Files and collections](../files/index.md)
- [State machine](../state-machine.md)
- [DateTime on MetaCPAN](https://metacpan.org/pod/DateTime)
