# Import a Wafer schedule

**Goal:** import or update an event schedule from a Wafer export.

**Audience:** system administrators.

## When to use this

Use this when the conference site is built with
[Wafer](https://github.com/CTPUG/wafer) and exports a
`pentabarf.xml`-style schedule. The file name does not choose the parser: use
`schedule_format = 'wafer'`, not `penta`, because Wafer changes several fields
that matter for stable re-imports.

For a general Pentabarf export, see
[Import a Pentabarf XML schedule](pentabarf-import.md). The common import
model, verification queries, and rollback steps are the same.

## Prerequisites

- SReview installed with a working database and web interface.
- A Wafer schedule URL or local file readable by the `sreview` user.
- The conference title from the export. It becomes the SReview event name and
  must match the `event` configuration used by `sreview-web` and
  `sreview-dispatch`.

A real export is the DebConf26 schedule:

```text
https://debconf26.debconf.org/schedule/pentabarf.xml
```

Its conference title is `DebConf26`.

## Steps

### 1. Configure the Wafer parser

Edit `/etc/sreview/config.pm`:

```perl
$schedule_format = 'wafer';
$schedule_options = {
    url => 'https://debconf26.debconf.org/schedule/pentabarf.xml',
};
$event = 'DebConf26';
```

`url` accepts an HTTP(S) URL or a local `file://` path. Use the conference
title from the export as `$event` so the web interface and dispatcher select
the same event.

### 2. Run the import

```bash
sudo -u sreview sreview-import
```

The import exits 0 when it succeeds. Wafer entries with
`recording/optout=true` are skipped. The importer may print
`Exiting eval via next` for each skipped entry; those messages do not fail the
import.

### 3. Inspect the event

Use the database connection from `dbistring`. For a default local PostgreSQL
installation:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, name from events order by id;"
sudo -u postgres psql -d sreview -c \
  "select name from rooms order by id;"
sudo -u postgres psql -d sreview -c \
  "select name, email from tracks order by id;"
sudo -u postgres psql -d sreview -c \
  "select id, title, starttime, endtime, state, upstreamid
   from talks order by starttime limit 10;"
```

Check that:

- the event name matches the Wafer conference title;
- talks start at the times in the XML (Wafer writes a complete ISO 8601
  timestamp with a UTC offset);
- talks are `waiting_for_files` with progress `waiting` until recordings are
  detected;
- tracks include any `No Track` entries that Wafer exports for talks without a
  track.

### 4. Re-import safely

Run the same import again:

```bash
sudo -u sreview sreview-import
```

Wafer's stable talk identifier is `event/@guid`, not `event/@id`, so
rescheduling a talk does not create a duplicate. Speaker rows are matched by
their upstream ID; talks, rooms, and tracks are updated in place.

If a talk disappears from the schedule, the import marks it `ignored` when it
is still in or before `waiting_for_files`. If it is already in progress or
published, it is left alone. Re-adding it restores it to
`waiting_for_files`.

### 5. Activate the event

Set `$event` to the conference title and restart the services that read it:

```bash
sudo systemctl restart sreview-web sreview-dispatch
```

## Verify

Count the imported talks and speakers before and after a second import:

```bash
sudo -u postgres psql -d sreview -c \
  "select count(*) from talks where event =
     (select id from events where name='DebConf26');"
sudo -u postgres psql -d sreview -c \
  "select count(*) from speakers where event =
     (select id from events where name='DebConf26');"
```

The counts must not change. Check a few start times against the Wafer schedule,
including a talk whose local time is not UTC; the stored `timestamptz` is
displayed in the database session time zone.

## Roll back

Restore the previous schedule configuration and re-import it:

```perl
$schedule_format = 'yaml';   # or the previous parser
$schedule_options = {
    url => 'file:///srv/sreview/schedule.yaml',
};
$event = 'myconf';          # the previous active event
```

```bash
sudo -u sreview sreview-import
sudo systemctl restart sreview-web sreview-dispatch
```

If the Wafer import created a new event and you want to remove it, delete its
talks and speakers first, then the event. Rooms and tracks may be shared with
other events; do not delete them blindly. Keep the Wafer export until the
previous schedule and database are verified.

## Notes

- Wafer is a variant of Pentabarf XML. Common field mapping and terminology
  are documented in the [Pentabarf reference](../reference/schedule/penta.md);
  the [Wafer reference](../reference/schedule/wafer.md) lists only the
  differences.
- Wafer puts the stable talk ID in `event/@guid`. `event/@id` is the schedule
  item's primary key and changes when a talk is rescheduled.
- Start times come from `event/date`, which includes a UTC offset.
  `event/start` is ignored.
- `recording/optout=true` filters the talk from the import. A `recording`
  element without `optout` is an error for that talk; Wafer's own export
  writes the field.
- The Wafer parser accepts a missing `persons` element and returns no
  speakers. This differs from the Pentabarf parser, which requires
  `<persons/>`.
- Wafer writes `No Track` for talks without a track. SReview creates or
  matches a track with that name, so those talks are not trackless in the
  database.
- Wafer's current export leaves `subtitle` and `abstract` empty. The
  description comes from `description`.
- Tested on Debian 13 with SReview 0.11.1-1 against the DebConf26 export. The
  file contained 134 event elements; 61 had `recording/optout=true` and were
  skipped, producing 73 talks, 69 speakers, 4 rooms, and 10 tracks. A second
  import left the talk and speaker counts unchanged. The test event was
  removed afterward.

## Related

- [Wafer reference](../reference/schedule/wafer.md)
- [Pentabarf reference](../reference/schedule/penta.md)
- [Import a Pentabarf XML schedule](pentabarf-import.md)
- [Schedule formats](../reference/schedule/index.md)
- [`sreview-import`](../reference/cli/sreview-import.md)
- [Tutorial chapter 4: Import a schedule](../tutorial/04-import-schedule.md)
