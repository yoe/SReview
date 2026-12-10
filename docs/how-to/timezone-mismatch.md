# Fix timezone or start-time mismatches

**Goal:** make a recording overlap its scheduled talk when the stored start
time is wrong.

**Audience:** system administrators.

## When to use this

Use this when a recording exists but its talk stays in `waiting_for_files`, or
`raw_talks` shows no overlap. The usual causes are a wrong `file_timezone`, a
schedule imported with the wrong local time, or a recording whose start time
comes from metadata that does not match the schedule.

For the detection options and capture rules, see
[Detection and filename conventions](../reference/detection/index.md).

## Prerequisites

- A configured input collection and a schedule already imported.
- The recorder's real timezone and the timezone used in the schedule.
- Database access to inspect `raw_files` and `raw_talks`.
- Permission to edit `/etc/sreview/config.pm` and run `sreview-detect`.

## Steps

### 1. Compare the schedule and the raw file

Set a known display timezone and inspect the talk and its raw files:

```bash
sudo -u postgres psql -d sreview <<'SQL'
set time zone 'UTC';
select id, title, starttime, endtime, state, progress
from talks where id = 1;
select id, filename, room, starttime, endtime, stream
from raw_files order by starttime;
select talkid, raw_filename, raw_start, raw_end, raw_total
from raw_talks where talkid = 1;
SQL
```

The talk times come from the imported schedule. The raw-file times come from
`parse_re` and `file_timezone`, or from the file's metadata when
`starttime_source = 'attribute'`.

If the raw file is offset by a fixed number of hours, suspect
`file_timezone`. If the raw file is correct but the talk is offset, suspect
the schedule.

### 2. Correct the filename timezone

For example, suppose a file named `13:00:10` is stored at `15:00:10` UTC
because `file_timezone` is two hours behind the recorder. Set the zone that
matches the recorder, for example UTC:

```perl
$file_timezone = 'UTC';
```

New files are parsed with the corrected zone on the next detection run.
Existing `raw_files` rows keep their old timestamps, so a talk that was
already cut from them has the wrong boundaries. Do not delete those rows;
continue with the recovery step below.

### 3. Recover talks that were already cut

Deleting a `raw_files` row would break references from cuts and `raw_talks`.
Instead, find the affected talks, discard their incorrect corrections, reset
them, shift the stored timestamps in place, and re-run detection.

First review the affected talks:

```sql
select distinct t.id, t.title, t.state, t.progress
from talks t
join raw_files rf on rf.room = t.room
where rf.filename like 'main/2026-06-01/%'
  and t.starttime::date = '2026-06-01'
  and t.state > 'waiting_for_files'::talkstate
  and t.state <> 'ignored'::talkstate
order by t.id;
```

The query matches by room and date because a wrong timezone can move a file
completely outside its talk, leaving no `raw_talks` row. It can include talks
in the room that were not cut from the bad file; review the list and narrow it
by room, date, or filename if needed.

Then run the recovery as one transaction. The temporary table keeps the same
affected set for the delete and update statements:

```sql
begin;
create temp table affected_talks on commit drop as
select distinct t.id
from talks t
join raw_files rf on rf.room = t.room
where rf.filename like 'main/2026-06-01/%'
  and t.starttime::date = '2026-06-01'
  and t.state > 'waiting_for_files'::talkstate
  and t.state <> 'ignored'::talkstate;

delete from corrections where talk in (select id from affected_talks);

update talks
set state = 'waiting_for_files', progress = 'waiting'
where id in (select id from affected_talks);

update raw_files
set starttime = starttime - '2 hours'::interval,
    endtime = endtime - '2 hours'::interval
where filename = 'main/2026-06-01/13:00:10.mp4';

commit;
```

Use the interval and sign that move the file to the correct time; use `+` for
a file stored too early. Scope the `raw_files` update to exactly the
recordings affected by the wrong zone; a broad pattern can shift unrelated
files.

Deleting corrections discards review work, and resetting the state can re-run
cutting and transcoding. Back up the database and review the affected list
before committing. Resetting a talk that has already been published may
re-run the publishing pipeline.

Then run detection:

```bash
sudo -u sreview sreview-detect --verbose
```

Detection redoes the overlap check for talks in `waiting_for_files` and sets
their progress. The dispatcher then handles them according to
`state_actions`.

### 4. Correct the schedule instead

If the raw file time is correct and the talk is wrong, fix the schedule
source and re-import it. Talks are matched by their stable upstream ID, so the
re-import updates the existing rows.

- Pentabarf: fix `day/@date` and `event/start`, then follow
  [Import a Pentabarf XML schedule](pentabarf-import.md).
- Wafer: fix `event/date`, then follow
  [Import a Wafer schedule](wafer-import.md).

Do not edit the talk times directly in the database unless the schedule source
cannot be fixed; the next import can overwrite manual changes.

### 5. Check the start-time source

If `starttime_source = 'attribute'`, the start time comes from the media
file's creation time and `file_timezone` is not used. Compare
`raw_files.starttime` with the file's real creation time. If the recorder's
metadata is wrong but the filename is reliable, switch to the filename:

```perl
$starttime_source = 'parse_re';
```

Then update the affected rows to the correct start and end times as shown
above. Do not delete `raw_files` rows when cuts may already reference them.

## Verify

Compare the talk and raw file again:

```bash
sudo -u postgres psql -d sreview <<'SQL'
set time zone 'UTC';
select id, title, state, progress
from talks where id = 1;
select filename, starttime, endtime
from raw_files where filename = 'main/2026-06-01/13:00:10.mp4';
select talk, property, property_value
from corrections where talk = 1;
select talkid, raw_filename, raw_start, raw_end, raw_total
from raw_talks where talkid = 1;
SQL
```

After the recovery, the talk should be `waiting_for_files`, the correction
rows should be gone, and `raw_talks` should contain a row with a non-zero
`raw_total`. If the talk is still in `waiting_for_files`, detection updates
its progress on the next run.

## Roll back

The deleted corrections and the reset talk state are not restored
automatically; use the database backup if you need them back. To undo the
in-place timestamp shift, apply the opposite interval:

```sql
update raw_files
set starttime = starttime + '2 hours'::interval,
    endtime = endtime + '2 hours'::interval
where filename = 'main/2026-06-01/13:00:10.mp4';
```

Then restore the previous `file_timezone` or `starttime_source`. Do not
delete `raw_files` rows that cuts may already reference. If you corrected the
schedule, re-import the previous schedule source and restart the services that
read the event configuration:

```bash
sudo systemctl restart sreview-web sreview-dispatch
```

## Notes

- PostgreSQL stores `timestamptz` in UTC and displays it in the session time
  zone. Use `set time zone 'UTC';` when comparing records.
- `file_timezone` is only used when `starttime_source = 'parse_re'`. The
  `attribute` source uses the media file's creation time.
- Detection associates a raw file with a talk by room, stream, and time
  overlap. A wrong time can move a file completely outside the talk's window.
- A talk is considered fully covered when the overlap is at least the
  scheduled length minus five seconds and the talk ended more than 20 minutes
  ago. Partial overlap leaves progress `running`.
- Tested on Debian 13 with SReview 0.11.1-1. A file named `13:00:10` was
  interpreted with a timezone two hours behind UTC and stored as `15:00:10`.
  A talk was set to `preview`/`done` with a correction row. The recovery
  transaction removed the correction, reset the talk to
  `waiting_for_files`/`waiting`, and shifted the timestamps by
  `- '2 hours'::interval`. Detection then set progress to `running` and
  restored the `raw_talks` overlap.

## Related

- [Detection and filename conventions](../reference/detection/index.md)
- [Configure filename detection](filename-detection.md)
- [Import a Pentabarf XML schedule](pentabarf-import.md)
- [Import a Wafer schedule](wafer-import.md)
- [`sreview-detect`](../reference/cli/sreview-detect.md)
- [Tutorial chapter 5: Add recordings and run detection](../tutorial/05-recordings-detection.md)
