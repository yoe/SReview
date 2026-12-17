# Configure filename detection

**Goal:** make `sreview-detect` recognize the filenames produced by your
recording system and attach each recording to the right room and time.

**Audience:** system administrators.

## When to use this

Use this when the recorder does not use SReview's default directory and
filename layout, or when one room produces multiple video streams. The default
layout is:

```text
/srv/sreview/incoming/main/2026-06-01/13:15:10.mp4
```

Detection must be able to extract a room, a date, and a time from each path.
If your recorder writes a different structure, configure `inputglob` and
`parse_re`.

For the full option reference, including the default pattern and the
`DateTime` capture rules, see
[Detection and filename conventions](../reference/detection/index.md).

## Prerequisites

- SReview installed and the event schedule imported, so the room names exist
  in the database.
- The `sreview` user can read the input collection.
- The recording system's timezone, and the timezone used in its filenames.
- Permission to edit `/etc/sreview/config.pm` and restart detection or the
  services that read the configuration.

## Steps

### 1. Map the recorder's path layout

This example recorder writes:

```text
/srv/sreview/incoming/room-main/2026-06-01/13-00-00.mp4
/srv/sreview/incoming/room-main-camera1/2026-06-01/13-00-00.mp4
```

The parts mean:

| Path part | Capture | Value |
|---|---|---|
| `room-main` | `room` | `main` |
| `-camera1` | `stream` | `camera1` |
| `2026-06-01` | `year`, `month`, `day` | `2026`, `06`, `01` |
| `13-00-00` | `hour`, `minute`, `second` | `13`, `00`, `00` |

The room name or its alternate name must already exist in the schedule. The
stream suffix is optional; the file without a suffix is the default stream.

### 2. Set the glob and parser

Edit `/etc/sreview/config.pm`:

```perl
$inputglob = '/srv/sreview/incoming/*/*/*';

$parse_re = '.*/room-(?<room>[^/-]+)(?:-(?<stream>[^/]+))?/(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})/(?<hour>\d{2})-(?<minute>\d{2})-(?<second>\d{2})';

$file_timezone = 'Europe/Brussels';
```

The `inputglob` root is the text before the first `*` for a `direct` input
collection. `parse_re` is matched against the whole path, so keep the `.*/`
prefix. `room` and `year` are required; the other date and time captures have
`DateTime` defaults when omitted.

If the recorder writes no time in the filename and does embed a creation time
in the media, set:

```perl
$starttime_source = 'attribute';
```

In that mode `file_timezone` is not used. See the
[detection reference](../reference/detection/index.md#start-time) for the
exact behaviour.

### 3. Run detection

```bash
sudo -u sreview sreview-detect --verbose
```

A matching new file produces a line like:

```text
found /srv/sreview/incoming/room-main/2026-06-01/13-00-00.mp4 ...passes regex ...is new... stored
```

A file that does not match the pattern is ignored. A zero-byte file that
matches the pattern fails during probing, exits non-zero, and rolls back the
run; see the empty-file check below.

### 4. Select an alternate stream

If a room records several streams, the talk uses the raw file whose stream
matches the talk's `active_stream`. The empty stream is the default.

To use a camera stream, set the talk's **Active stream** to `camera1` in the
overview edit dialog. A talk that has already been cut must be cut again to
use the new stream.

The stream capture is optional. To ignore streams entirely, use a pattern
without the `(?:-(?<stream>[^/]+))?` group.

### 5. Test an unmatched filename

These checks use a disposable collection. For the test, set `inputglob` to
the test root and restore the real input root afterward:

```perl
$inputglob = '/srv/sreview/incoming-test/*/*/*';
```

Create a valid recording whose path does not match `parse_re`:

```bash
sudo mkdir -p /srv/sreview/incoming-test/unmatched/2026-06-01
sudo chown -R sreview:sreview /srv/sreview/incoming-test
sudo -u sreview cp /srv/sreview/incoming/main/2026-06-01/13:00:00.mp4 \
  /srv/sreview/incoming-test/unmatched/2026-06-01/13-00-00.mp4
```

Run detection:

```bash
sudo -u sreview sreview-detect --verbose
```

The output is:

```text
searching collection at /srv/sreview/incoming-test, accessing for files using SReview::Files::Access::direct

found /srv/sreview/incoming-test/unmatched/2026-06-01/13-00-00.mp4
done
```

The path is reported as found but has no `passes regex` marker. Detection exits
0, continues with the other files, and creates no `raw_files` row for it.

### 6. Test an empty file

Remove the unmatched file and create a zero-byte file whose name does match
the pattern:

```bash
sudo rm -rf /srv/sreview/incoming-test/unmatched
sudo mkdir -p /srv/sreview/incoming-test/room-main/2026-06-01
sudo chown -R sreview:sreview /srv/sreview/incoming-test/room-main
sudo -u sreview touch /srv/sreview/incoming-test/room-main/2026-06-01/14-00-00.mp4
```

Run detection:

```bash
sudo -u sreview sreview-detect --verbose
```

The file passes the regex and is reported as new, but probing it fails:

```text
found /srv/sreview/incoming-test/room-main/2026-06-01/14-00-00.mp4 ...passes regex ...is newCan't close(GLOB(...)) filehandle: '' at /usr/share/perl5/Media/Convert/Asset.pm line 1083
Issuing rollback() due to DESTROY without explicit disconnect() of DBD::Pg::db handle ...
```

`sreview-detect` exits non-zero and rolls back the transaction. No
`raw_files` rows are stored, including for valid files processed earlier in
the same run. A zero-byte file is usually still being written, and the next
scheduled run detects it once the recording is complete. If the recording
was aborted and the file stays empty, every run aborts until the file is
removed.

!!! note "Skipping an unprobeable file is planned"

    Detection should skip a file whose asset cannot be constructed, report it,
    and commit the valid files from the same run. The empty file would then be
    retried on the next run.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/53)

## Verify

Check the inserted raw file, its room, and its parsed start time:

```bash
sudo -u postgres psql -d sreview -c \
  "select rf.filename, r.name as room, rf.starttime, rf.endtime, rf.stream
   from raw_files rf join rooms r on r.id = rf.room
   where rf.filename like 'room-%'
   order by rf.id;"
```

Check the overlap against the scheduled talk:

```bash
sudo -u postgres psql -d sreview -c \
  "select talkid, raw_filename, raw_start, raw_end, raw_total
   from raw_talks
   where raw_filename like 'room-%';"
```

Run detection again:

```bash
sudo -u sreview sreview-detect --verbose
```

The same files should be reported as `is known`, and the `raw_files` count
must not grow. Detection only re-probes an existing file when its modification
time changes.

Detection updates a talk's progress only while the talk is still in
`waiting_for_files`. If the talk has already moved on, the raw file is still
recorded and appears in `raw_talks`, but its progress is not changed.

## Roll back

Restore the previous `inputglob`, `parse_re`, `file_timezone`, and
`starttime_source` values. For the example layout, remove test recordings and
their `raw_files` rows:

```sql
delete from raw_files where filename like 'room-%';
```

`sreview-detect` is normally run from cron or by hand, so no service restart
is needed after restoring the configuration.

## Notes

- `parse_re` is matched against the full path or URL. `room` is required;
  `year` is required when `starttime_source = 'parse_re'`.
- `file_timezone` must match the timezone in which the recorder wrote the
  filename. A mismatch places the raw file at the wrong time and it will not
  overlap the talk.
- `room` is resolved against `rooms.altname` and `rooms.name`. Import the
  schedule before running detection.
- With multiple streams, the default recording has an empty stream. Set the
  talk's active stream to an alternate value only when the default is
  unusable.
- Detection measures overlap and sets progress; it does not change the talk
  state. The dispatcher advances the state.
- A talk is considered complete when the overlap is at least the scheduled
  length minus five seconds and the talk ended more than 20 minutes ago.
- For S3 input, `inputglob` is the bucket name, not a filesystem glob. The
  same relative names must resolve on every host.
- Tested on Debian 13 with SReview 0.11.1-1 using a custom
  `room-<room>/<date>/<HH-MM-SS>.mp4` layout. Detection inserted the default
  and camera streams with the correct room and start time, and a second run
  did not duplicate them. A non-matching file was ignored with exit 0 and no
  row. A zero-byte file that matched the pattern made detection exit 1 and
  roll back the run, including a valid file processed earlier. The test talk
  was already past `waiting_for_files`, so its progress was not changed.

## Related

- [Detection and filename conventions](../reference/detection/index.md)
- [`sreview-detect`](../reference/cli/sreview-detect.md)
- [Tutorial chapter 5: Add recordings and run detection](../tutorial/05-recordings-detection.md)
- [Files and collections](../reference/files/index.md)
- [State machine](../reference/state-machine.md)
