# 5. Add recordings and run detection

**Goal:** connect media files to scheduled talks, run `sreview-detect`, and
understand why one talk stays waiting.

The schedule says when a talk happened. A raw file (recording) is an
unprocessed media file that covers some time in a room. Detection reads the
filename, probes the raw file, and stores its metadata in the `raw_files`
table. It then compares the raw file's time range with each talk's
scheduled time range.

This chapter adds two recordings to the quickstart lab:

- a second main-room recording that starts ten seconds late, so the second
  talk has only 50 seconds of overlap with its 1-minute schedule;
- a workshop recording that covers the workshop talk.

The quickstart recording at 13:00 is already present. The late recording is
deliberate: it leaves the second talk incomplete so later chapters have an
example to diagnose.

## 1. Filename conventions

The lab uses the default input glob and filename parser. Read them:

```bash
docker compose exec worker sreview-config --get=inputglob
docker compose exec worker sreview-config --get=parse_re
docker compose exec worker sreview-config --get=file_timezone
docker compose exec worker sreview-config --get=starttime_source
```

The input glob is `/srv/sreview/incoming/*/*/*`. The default parser is:

```text
.*/(?<room>[^/]+)(?<stream>(-[^/-]+)?)/(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})/(?<hour>\d{2}):(?<minute>\d{2}):(?<second>\d{2})
```

That means a path such as:

```text
main/2026-06-01/13:15:10.mp4
```

provides:

| Capture | Value | Meaning |
|---|---|---|
| `room` | `main` | Room name. It must match a room in the schedule. |
| `stream` | empty | Optional video stream suffix. |
| `year` | `2026` | Recording year. |
| `month` | `06` | Recording month. |
| `day` | `01` | Recording day. |
| `hour` | `13` | Recording hour. |
| `minute` | `15` | Recording minute. |
| `second` | `10` | Recording second. |

`file_timezone` says how to interpret those values. The lab uses UTC, and
the tutorial schedule also uses UTC. If those disagree with the recording
system, detection places the file at the wrong time and the talk does not
match.

For a recorder with a different directory or time layout, see
[Configure filename detection](../how-to/filename-detection.md). If a
recording exists but has no overlap with its talk, see
[Fix timezone or start-time mismatches](../how-to/timezone-mismatch.md).

`starttime_source` is `parse_re` in the lab, so the start time comes from the
filename. The alternative, `attribute`, reads the file's creation time from
its media metadata.

The `stream` component is optional. It selects between multiple video
streams when a room records more than one. A talk's active stream must match
the raw file's stream for the `raw_talks` view to associate them. The lab's
files have an empty stream and the talks have an empty active stream.

## 2. Add the tutorial recordings

Run the tutorial recording helper:

```bash
./docs/examples/tutorial/seed-recordings.sh
```

It ensures the quickstart recording exists and adds:

```text
docs/examples/quickstart/quickstart-lab/incoming/main/2026-06-01/13:15:10.mp4
docs/examples/quickstart/quickstart-lab/incoming/workshop/2026-06-01/14:00:00.mp4
```

The recordings are 65-second synthetic H.264/AAC files. The first starts at
13:00 and covers the quickstart talk. The second starts at 13:15:10, ten
seconds after the second talk; it covers 13:15:10 through 13:16:15. The
workshop one starts at 14:00 and covers the workshop talk.

## 3. Run detection

```bash
docker compose exec worker sreview-detect --verbose
```

Expected output includes one `found ... passes regex ... is new... stored`
line for each file, then `done`. The three raw files are in the input
collection and their records are in the `raw_files` table.

Inspect the `raw_files` table:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select raw_files.id, raw_files.filename, rooms.name as room, raw_files.starttime, raw_files.endtime, raw_files.stream from raw_files join rooms on rooms.id = raw_files.room order by raw_files.starttime;"
```

Expected:

```text
 id |             filename             |   room   |       starttime        |        endtime         | stream
----+----------------------------------+----------+------------------------+------------------------+--------
  1 | main/2026-06-01/13:00:00.mp4     | main     | 2026-06-01 13:00:00+00 | 2026-06-01 13:01:05+00 |
  2 | main/2026-06-01/13:15:10.mp4     | main     | 2026-06-01 13:15:10+00 | 2026-06-01 13:16:15+00 |
  3 | workshop/2026-06-01/14:00:00.mp4 | workshop | 2026-06-01 14:00:00+00 | 2026-06-01 14:01:05+00 |
(3 rows)
```

## 4. See how overlap is computed

The `raw_talks` view combines raw-file records with talks and computes the overlap:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select talkid, slug, raw_filename, raw_start, raw_end, raw_total from raw_talks order by talkid, raw_start;"
```

Expected:

```text
 talkid |      slug       |           raw_filename           |       raw_start        |        raw_end         | raw_total
--------+-----------------+----------------------------------+------------------------+------------------------+-----------
      1 | quickstart-talk | main/2026-06-01/13:00:00.mp4     | 2026-06-01 13:00:00+00 | 2026-06-01 13:01:05+00 | 00:01:00
      2 | second-talk     | main/2026-06-01/13:15:10.mp4     | 2026-06-01 13:15:10+00 | 2026-06-01 13:16:15+00 | 00:00:50
      3 | workshop-talk   | workshop/2026-06-01/14:00:00.mp4 | 2026-06-01 14:00:00+00 | 2026-06-01 14:01:05+00 | 00:01:00
```

`raw_total` is the overlapping time, not the file duration. The quickstart
and workshop files cover their full one-minute talks, so their overlap is
one minute. The late second file overlaps the second talk for only 50
seconds.

Detection considers a talk fully covered when the overlap is at least the
scheduled length minus five seconds. That tolerance is for rounding, not for
missing media: the default `parse_re` records timestamps with one-second
granularity, while the lengths probed from raw files can have fractional
seconds. Without the tolerance, that rounding difference could leave a
fully recorded talk in `waiting_for_files` forever.

If a recording is genuinely missing or too short because of a technical
problem, the tolerance does not help. The talk still stays in
`waiting_for_files`, with no overlapping file or with partial progress. An
administrator can move the talk to `cutting` manually from the overview to
process the material that is available. The tutorial leaves the late second
talk in place as the incomplete example.

Check the talk states and progress:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks order by starttime;"
```

Expected:

```text
 id |       title       |       state       | progress
----+-------------------+-------------------+----------
  1 | A quickstart talk | waiting_for_files | done
  2 | A second talk     | waiting_for_files | running
  3 | A workshop talk   | waiting_for_files | done
(3 rows)
```

Two talks have progress `done`. The second has progress `running`: a raw
file exists, but there is not enough overlapping time to call it complete.
All three states are still `waiting_for_files`. Detection sets progress; the
dispatcher moves the state. Chapter 6 runs the dispatcher.

The overview shows the same three talks. A talk with progress `done` is ready
for the dispatcher; the second is not.

## 5. Re-run detection

Run detection again without changing anything:

```bash
docker compose exec worker sreview-detect
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select count(*) from raw_files;"
```

The count stays at 3. Detection is safe to run from cron: existing files
update their length and modification time, and new files are added. It does
not create duplicate raw-file rows for the same filename.

## Detection options

- `--verbose` shows each file, whether it matches the parser, and whether it
  is new or known.
- `--process-max=N` limits how many files one run processes; `0` means no
  limit.
- `--day-finished` moves all waiting talks that have at least some content
  forward. It exists for the final talk of a day, when the recording stops
  early. Do not use it here: it would force the late second talk forward
  with a missing beginning. The later chapters use that talk as the
  incomplete example.

For one genuinely missing recording, an administrator can instead move that
single talk to `cutting` manually from the overview. That processes the
material that exists without forcing every partial talk forward.

The lab runs detection manually. A production installation usually runs it
from cron; chapter 10 covers continuous operation.

## Exercise

1. Run the tutorial recording helper if you have not already.
2. Run `sreview-detect --verbose` and confirm three `found ... stored` lines.
3. Query `raw_files`, `raw_talks`, and `talks`.
4. Confirm that the quickstart and workshop talks have progress `done`.
5. Confirm that the second talk has progress `running` and `raw_total`
   `00:00:50`.
6. Run detection again and confirm that `raw_files` still has three rows.
7. Do not run `--day-finished` for this lab.

## Checkpoint

You should be able to show:

- three raw files: main at 13:00, main at 13:15:10, workshop at 14:00;
- `raw_talks` totals of `00:01:00`, `00:00:50`, and `00:01:00`;
- quickstart and workshop progress `done`;
- second talk progress `running`;
- all three talk states still `waiting_for_files`;
- `raw_files` still at three rows after a second detection run.

## If it went wrong

### No files are detected

Check each of these:

- the file is under the `inputglob` path;
- the path matches `parse_re`'s room, date, and time layout;
- the room name exists in the schedule;
- `file_timezone` matches the timezone used in the filename and the
  schedule;
- the file is readable by the worker container.

Run `sreview-detect --verbose` and compare the path it prints with the
pattern. The lab's paths are:

```text
docs/examples/quickstart/quickstart-lab/incoming/main/2026-06-01/13:00:00.mp4
docs/examples/quickstart/quickstart-lab/incoming/main/2026-06-01/13:15:10.mp4
docs/examples/quickstart/quickstart-lab/incoming/workshop/2026-06-01/14:00:00.mp4
```

### A talk stays in `waiting_for_files`

If progress is `waiting`, no raw file overlaps the talk. Check the room,
date, time, and timezone. If progress is `running`, some content was found
but not enough. The late second talk is the deliberate example.

The five-second tolerance does not compensate for a missing or truncated
recording. If you want to process the available material anyway, an
administrator can move that talk to `cutting` manually from the overview;
the cut will be missing the unrecorded interval. The tutorial leaves the
late second talk unchanged for the later troubleshooting chapters.

### The late talk was forced forward

You ran `--day-finished`, or you changed the schedule or filename so the
overlap became long enough. The second talk is meant to stay incomplete for
the later chapters. Reset the lab if you need to start over.

### The raw file has the wrong start time

The filename time is parsed with `file_timezone`, and
`starttime_source=parse_re`. Check both values. If the source should come
from media metadata instead, `starttime_source=attribute` is the
alternative.

### The file is found but not associated with a talk

The room and active stream must match. Check the room name in the schedule
and the filename. For a multi-stream room, check the `stream` component and
the talk's active stream.

## What you learned

- A raw file (recording) is an unprocessed media file in the input
  collection; the `raw_files` table stores its metadata and time range.
- Filename conventions, `inputglob`, `parse_re`, `file_timezone`, and
  `starttime_source` determine the recording's room and start time.
- Detection computes overlap, not file duration.
- Progress `done` means enough content was found; `running` means partial
  content. The state stays `waiting_for_files` until the dispatcher runs.
- The five-second tolerance is for timestamp rounding, not for missing
  recordings.
- A late recording can leave a talk incomplete even though a file exists.
- Detection is safe to re-run and does not duplicate raw-file rows.

## Next

[Chapter 6: Cutting and previews](06-cutting-previews.md) runs the
dispatcher, cuts the two ready talks, and generates their previews. The late
second talk stays waiting; the later chapters use it for troubleshooting.
The [quickstart](../quickstart/docker.md) shows the dispatcher command if
you want to run it outside the tutorial.

Keep the lab, the imported schedule, and the raw files for the next chapter.
