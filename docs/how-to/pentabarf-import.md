# Import a Pentabarf XML schedule

**Goal:** import or update an event schedule from a Pentabarf XML export.

**Audience:** system administrators.

## When to use this

Use this when the conference management system exports Pentabarf XML. It is
the preferred schedule format for SReview and is produced by most conference
tools.

For the Wafer variant, use the `wafer` parser instead; see
[Schedule formats](../reference/schedule/index.md). For the YAML format used
in the tutorial, see
[Tutorial chapter 4](../tutorial/04-import-schedule.md).

## Prerequisites

- SReview installed with a working database and web interface.
- A Pentabarf XML file, either local or reachable over HTTP(S).
- The `sreview` user can read the local file.
- The event name is known. The Pentabarf `conference/title` becomes the
  SReview event name, and it must match the `event` configuration used by
  `sreview-web` and `sreview-dispatch`.

## Steps

### 1. Prepare the XML

A real export is the FOSDEM 2026 archive:

```text
https://archive.fosdem.org/2026/schedule/xml
```

Its conference title is `FOSDEM 2026`; use that as `$event` if you import this
file. The archive is large, so a full import can take a minute or more.

A minimal file has a schedule root, one conference, one day, one room, and
one talk:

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

The current parser expects a `persons` element even when a talk has no
speakers. Include an empty `<persons/>` in that case.

### 2. Configure the parser

Edit `/etc/sreview/config.pm` on the host that runs `sreview-import`:

```perl
$schedule_format = 'penta';
$schedule_options = {
    url => 'file:///srv/sreview/schedule.xml',
};
$event = 'testevent';
```

For the FOSDEM archive, use the URL and conference title instead:

```perl
$schedule_format = 'penta';
$schedule_options = {
    url => 'https://archive.fosdem.org/2026/schedule/xml',
};
$event = 'FOSDEM 2026';
```

`url` accepts a local `file://` path or an HTTP(S) URL. The `event` value must
match the conference title for the web interface and dispatcher to use the
imported talks. Importing itself uses the conference title from the file.

### 3. Run the import

```bash
sudo -u sreview sreview-import
```

The command exits 0 when the import succeeds. Any parser or SQL error should
be treated as a failed import; do not continue with a partial schedule.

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

- the event name matches the conference title;
- the room exists;
- the talk start and end times match the schedule;
- the talk is in `waiting_for_files` with progress `waiting` until a recording
  is detected;
- the speaker has the expected ID.

### 5. Re-import safely

Run the same import again:

```bash
sudo -u sreview sreview-import
```

Talks, rooms, and tracks are matched by stable IDs or names, so the second
import updates the existing rows instead of duplicating them. Pentabarf
speaker IDs also make speaker rows idempotent.

To update a talk, change its title, start, duration, or other fields in the
XML and run the import again. To remove a talk, delete its `event` element and
re-import. If the talk is still in or before `waiting_for_files`, the import
marks it `ignored`. If it is already in progress or published, the import
leaves it alone. Adding the talk back and re-importing restores it to
`waiting_for_files`.

### 6. Activate the event

If this is a new event, set `$event` to the conference title in
`/etc/sreview/config.pm` and restart the services that read it:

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

The talk count must stay the same. The speaker count should also stay the
same when the Pentabarf file uses `person/@id`.

Check the imported times:

```bash
sudo -u postgres psql -d sreview -c \
  "select title, starttime, endtime from talks
   where event = (select id from events where name='testevent')
   order by starttime;"
```

## Roll back

Restore the previous schedule configuration:

```perl
$schedule_format = 'yaml';   # or the previous parser
$schedule_options = {
    url => 'file:///srv/sreview/schedule.yaml',
};
$event = 'myconf';           # the previous active event
```

Then re-import the previous schedule:

```bash
sudo -u sreview sreview-import
sudo systemctl restart sreview-web sreview-dispatch
```

If the Pentabarf import created a new event and you want to remove it, delete
its talks and speakers first, then the event. Rooms and tracks are matched by
name or ID and may be shared with other events; do not delete them blindly.
Keep the XML file until you have confirmed that the previous schedule and the
database are correct.

## Notes

- A Pentabarf `conference` is an SReview event; a Pentabarf `event` element is
  an SReview talk.
- Use stable `event/@id` and `person/@id` values. Changing them makes the
  import treat the talk or speaker as new.
- `event/start` and `event/duration` accept minutes only; seconds are not
  accepted.
- The parser does not read talk flags, `extra_data`, or the `filtered`
  attribute. Use the `filtered` parser if you need to filter talks.
- A missing `<persons>` element currently causes an error even though the
  schedule schema allows it to be omitted. Include `<persons/>`.
- Tested on Debian 13 with SReview 0.11.1-1 using a minimal one-talk file
  and the FOSDEM 2026 archive. The minimal file was re-imported, updated,
  removed, and restored, producing the expected `ignored` and
  `waiting_for_files` states. The FOSDEM archive produced 1,079 talks and
  1,216 speakers; a second import left both counts unchanged.

## Related

- [Pentabarf XML reference](../reference/schedule/penta.md)
- [Schedule formats](../reference/schedule/index.md)
- [`sreview-import`](../reference/cli/sreview-import.md)
- [Tutorial chapter 4: Import a schedule](../tutorial/04-import-schedule.md)
- [Dispatch and scheduling configuration](../reference/configuration/dispatch-and-scheduling.md)
