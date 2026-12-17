# Import a schedule

**Goal:** import or update an event schedule from Pentabarf XML, Wafer, or
YAML.

**Audience:** system administrators and event organisers.

## When to use this

Use this when a conference management system exports a schedule, or when you
maintain a small schedule by hand. `sreview-import` creates or updates events,
rooms, tracks, speakers, and talks.

Choose the parser that matches the source file:

| Source | `schedule_format` | Notes |
|---|---|---|
| Pentabarf XML | `penta` | Preferred format; produced by most conference management systems. |
| Wafer | `wafer` | Wafer exports a `pentabarf.xml`-style file, but needs its own parser. |
| YAML | `yaml` | SReview-specific format for small or custom schedules. One event per document. |

The file name does not select the parser. A Wafer export is often called
`pentabarf.xml`, but it still needs `schedule_format = 'wafer'`.

For the complete field mapping and parser-specific limitations, see the
[schedule format reference](../reference/schedule/index.md).

## Prerequisites

- SReview installed with a working database and web interface.
- A schedule file readable by the `sreview` user, or an HTTP(S) URL.
- The event name from the schedule. It must match the `event` configuration
  used by `sreview-web` and `sreview-dispatch`.
- Stable IDs for talks, tracks, and speakers where the format supports them.
  They make re-imports update existing rows instead of creating duplicates.

## Steps

### 1. Prepare the schedule

#### Pentabarf XML

A minimal Pentabarf file has a schedule root, one conference, one day, one
room, and one talk:

```xml
<schedule>
  <conference>
    <title>testevent</title>
  </conference>
  <day date="2026-06-01">
    <room name="main">
      <event id="quickstart-talk">
        <slug>quickstart-talk</slug>
        <title>A quickstart talk</title>
        <start>13:00</start>
        <duration>00:30</duration>
        <description>A description.</description>
        <track>main</track>
        <persons>
          <person id="sammy">Sammy Speaker</person>
        </persons>
      </event>
    </room>
  </day>
</schedule>
```

The fields that matter are:

- `conference/title`: the SReview event name.
- `day/@date`: the date used for the talk start time.
- `room/@name`: the room name. It must match the room part of the recording
  filenames.
- `event/@id`: the stable talk ID used by re-imports.
- `event/slug`: the stable output filename stem. It is required.
- `event/start` and `event/duration`: `HH:MM` only.
- `event/persons/person`: speaker names; `person/@id` is the stable speaker
  ID.

The Pentabarf parser currently expects a `persons` element even when a talk
has no speakers. Include an empty `<persons/>` in that case; omitting it causes
an error.

!!! bug "A missing persons element is rejected"

    The schedule XSD declares `persons` optional, and omitting it should
    import the talk with no speakers.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/34)

A real Pentabarf export is the FOSDEM 2026 archive:

```text
https://archive.fosdem.org/2026/schedule/xml
```

Its conference title is `FOSDEM 2026`. The archive is large, so a full import
can take a minute or more.

#### Wafer

A real Wafer export is the DebConf26 schedule:

```text
https://debconf26.debconf.org/schedule/pentabarf.xml
```

Its conference title is `DebConf26`. Use `schedule_format = 'wafer'`, not
`penta`.

Wafer is a variant of Pentabarf XML. The differences that affect imports are:

- the stable talk ID is `event/@guid`, not `event/@id`;
- start times come from `event/date`, which includes a UTC offset;
  `event/start` is ignored;
- `recording/optout=true` skips that talk;
- talks without a track carry the track name `No Track`.

See the [Wafer reference](../reference/schedule/wafer.md) for the complete
list of differences.

#### YAML

The YAML parser reads one event per document. A minimal file looks like this:

```yaml
---
name: testevent
timezone: UTC
talks:
  - title: A YAML talk
    slug: yaml-talk
    id: yaml-talk
    starttime: 2026-06-02 10:00
    length_minutes: 30
    room:
      name: side
      altname: side
      outputname: side
    track:
      name: workshop
      email: workshop@example.com
      id: workshop
    subtitle: Schedule import test
    description: A talk imported from a YAML schedule.
    speakers:
      - name: Yara Yaml
        email: yara@example.com
```

The top-level `name` is the event name. `timezone` applies to the event and is
optional; if it is omitted, the local timezone is used. Each talk needs a
`title`, a `starttime` in `YYYY-MM-DD HH:MM` form, and a `room` mapping.

Use the mapping form for rooms and tracks. A bare string such as
`room: main` is not supported. Speaker entries can be mappings with `name` and
optional `email`, or bare strings.

!!! bug "YAML speaker IDs are not supported"

    A stable speaker `id` is intended so re-import can update existing rows,
    but the YAML parser currently ignores it and inserts new rows.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/29)

No known conference management system writes this YAML format. Use it for
hand-written schedules or a custom exporter; otherwise prefer Pentabarf or
Wafer.

### 2. Configure the parser

Edit `/etc/sreview/config.pm` on the host that runs `sreview-import`.

For Pentabarf XML:

```perl
$schedule_format = 'penta';
$schedule_options = {
    url => 'file:///srv/sreview/schedule.xml',
};
$event = 'testevent';
```

For Wafer:

```perl
$schedule_format = 'wafer';
$schedule_options = {
    url => 'https://debconf26.debconf.org/schedule/pentabarf.xml',
};
$event = 'DebConf26';
```

For YAML:

```perl
$schedule_format = 'yaml';
$schedule_options = {
    url => 'file:///srv/sreview/schedule.yaml',
};
$event = 'testevent';
```

`url` accepts a local `file://` path or an HTTP(S) URL. The `event` value must
match the event name in the schedule for the web interface and dispatcher to
use the imported talks. Importing itself uses the name from the schedule.

### 3. Run the import

```bash
sudo -u sreview sreview-import
```

The command exits 0 when the import succeeds. Treat any parser or SQL error as
a failed import; do not continue with a partial schedule.

Wafer entries with `recording/optout=true` are skipped. The importer may print
`Exiting eval via next` for each skipped entry; those messages do not fail the
import.

### 4. Inspect the result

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
   from talks order by starttime;"
sudo -u postgres psql -d sreview -c \
  "select name, upstreamid from speakers order by id;"
```

Check that:

- the event name matches the conference title or YAML `name`;
- the room exists and matches the recording directory name;
- the talk start and end times match the schedule;
- the talk is in `waiting_for_files` with progress `waiting` until a recording
  is detected;
- the speaker has the expected upstream ID, or for YAML, the expected name.

Format-specific checks:

- Wafer stores the complete timestamp with its UTC offset; the database
  displays it in the session time zone.
- Wafer creates a `No Track` track for talks without a track.
- YAML start times have minute precision.

### 5. Re-import safely

Run the same import again:

```bash
sudo -u sreview sreview-import
```

Talks, rooms, and tracks are matched by stable IDs or names, so a second
import updates existing rows instead of duplicating them. Speaker rows are
idempotent when the parser exposes a speaker ID.

| Format | Stable talk ID | Stable speaker ID |
|---|---|---|
| Pentabarf | `event/@id` | `person/@id` |
| Wafer | `event/@guid` | `person/@id` |
| YAML | `id`, falling back to `slug` | Not exposed |

To update a talk, change its title, start, duration, or other fields in the
schedule and run the import again. To remove a talk, delete it from the
schedule and re-import. If the talk is still in or before
`waiting_for_files`, the import marks it `ignored`. If it is already in
progress or published, the import leaves it alone. Adding the talk back and
re-importing restores it to `waiting_for_files`.

YAML flags are merged into the existing flag set on re-import. A flag removed
from the YAML file is not automatically cleared from the talk.

### 6. Activate the event

Set `$event` to the schedule's event name in `/etc/sreview/config.pm` and
restart the services that read it:

```bash
sudo systemctl restart sreview-web sreview-dispatch
```

The dispatcher and web interface must use the same event name.

## Verify

Run the import twice and compare the row counts:

```bash
sudo -u postgres psql -d sreview -c \
  "select count(*) from talks where event =
     (select id from events where name='testevent');"
sudo -u postgres psql -d sreview -c \
  "select count(*) from speakers where event =
     (select id from events where name='testevent');"
```

The talk count must stay the same. The speaker count should also stay the same
when the format exposes stable speaker IDs; YAML can add duplicate speaker rows
on every import.

Check the imported times:

```bash
sudo -u postgres psql -d sreview -c \
  "select title, starttime, endtime from talks
   where event = (select id from events where name='testevent')
   order by starttime;"
```

## Roll back

Restore the previous schedule configuration and re-import it:

```perl
$schedule_format = 'yaml';   # or the previous parser
$schedule_options = {
    url => 'file:///srv/sreview/schedule.yaml',
};
$event = 'myconf';           # the previous active event
```

```bash
sudo -u sreview sreview-import
sudo systemctl restart sreview-web sreview-dispatch
```

If the import created a new event and you want to remove it, delete its talks
and speakers first, then the event. Rooms and tracks are matched by name or ID
and may be shared with other events; do not delete them blindly. Keep the
schedule source until the previous schedule and database are verified.

## Notes

- An imported conference or YAML document is an SReview event; each schedule
  item is a talk.
- Use stable IDs. Pentabarf uses `event/@id` and `person/@id`; Wafer uses
  `event/@guid`; YAML uses the talk `id` and track `id`. Changing an ID makes
  the importer treat the item as new.
- Removing a talk marks it `ignored` only while it is in or before
  `waiting_for_files`. Talks that are already in progress or published are left
  alone.
- Pentabarf `event/start` and `event/duration` accept minutes only; seconds are
  not accepted. Wafer uses the complete `event/date` timestamp instead.
- The Pentabarf parser currently requires a `<persons>` element, even if it
  is empty. Wafer accepts a missing `persons` element.
- Wafer puts the stable talk ID in `event/@guid`. `event/@id` is the schedule
  item's primary key and changes when a talk is rescheduled.
- Wafer start times come from `event/date`; `event/start` is ignored. Wafer's
  current export leaves `subtitle` and `abstract` empty and uses
  `description` for the description.
- `recording/optout=true` filters a Wafer talk from the import. A `recording`
  element without `optout` is an error for that talk; Wafer's own export
  writes the field.
- Pentabarf does not read talk flags or `extra_data`, and does not implement
  the `filtered` attribute. The `filtered` wrapper parser is intended for
  filtering, but currently fails before importing; see
  [metaparsers](../reference/schedule/index.md#metaparsers).
- YAML supports one event per document, does not expose `extra_data`, and does
  not accept bare string rooms or tracks.
- Tested on Debian 13 with SReview 0.11.1-1 and 0.12.0-1.

## Related

- [Schedule formats](../reference/schedule/index.md)
- [Pentabarf XML reference](../reference/schedule/penta.md)
- [Wafer reference](../reference/schedule/wafer.md)
- [YAML schedule format](../reference/schedule/yaml.md)
- [`sreview-import`](../reference/cli/sreview-import.md)
- [Tutorial chapter 4: Import a schedule](../tutorial/04-import-schedule.md)
- [Fix timezone or start-time mismatches](timezone-mismatch.md)
