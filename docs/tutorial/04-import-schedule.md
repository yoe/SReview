# 4. Import a schedule

**Goal:** understand where talk times come from, import the tutorial
schedule, and see how re-importing updates the database.

The schedule is the source of truth for **when** a talk happened and for its
metadata. Detection compares recording times with scheduled times, so a
wrong schedule means a talk will not match its recording.

This chapter replaces the one-talk quickstart schedule in the lab with the
tutorial schedule. The tutorial schedule adds a second room, a second main
talk, a workshop talk, tracks, extra speakers, and a flag. The quickstart
talk keeps its stable ID, so the import updates it instead of duplicating it.

## Schedule formats

`sreview-import` chooses a parser from the `schedule_format` configuration
value. The supported parsers include:

| Format | `schedule_format` | Typical source |
|---|---|---|
| YAML | `yaml` | A hand-written or generated YAML file. |
| Pentabarf XML | `penta` | Conference management exports. |
| Wafer | `wafer` | Wafer-based conference sites. |
| iCalendar | `ics` | An ICS export. |
| Multi | `multi` | Several schedules combined. |
| Filtered | `filtered` | Another parser with filtering applied. |

The lab uses `yaml`:

```bash
docker compose exec worker sreview-config --get=schedule_format
docker compose exec worker sreview-config --get=schedule_options
```

Expected:

```text
"yaml"
{"url":"file:\/\/\/srv\/sreview\/schedule.yaml"}
```

The `schedule_options` value tells the parser where the schedule is. The
worker mounts the lab schedule at `/srv/sreview/schedule.yaml`, so the
file URL stays inside the container.

The other parsers take their own options, usually a URL or a file. The
[Reference](../reference/index.md) will cover each format; this chapter
focuses on the YAML format used by the tutorial.

## The tutorial schedule

The full tutorial schedule is
`docs/examples/tutorial/schedule.yaml`:

```yaml
--8<-- "examples/tutorial/schedule.yaml"
```

The fields in this file are:

| Field | Required | Meaning |
|---|---|---|
| `name` | Yes | Event name. It must match the configured active event for the web interface and dispatcher to use it. |
| `timezone` | No | Event timezone. The tutorial uses UTC. The recording filenames must be interpreted in the same timezone; the lab sets `file_timezone` to UTC. |
| `talks` | Yes | List of talks. |
| `title` | Yes | Talk title. |
| `slug` | No | Stable output filename stem. If omitted, it is generated from the title. |
| `id` | No | Stable upstream ID used by re-imports. If omitted, the slug is used. |
| `starttime` | Yes | Start time in `YYYY-MM-DD HH:MM` form. The parser has minute precision. |
| `endtime` | One of | End time in the same form. |
| `length_minutes` | One of | Alternative to `endtime`. |
| `room` | Yes | Room mapping with `name`, `altname`, and `outputname`. |
| `track` | No | Track mapping with `name`, `email`, and `id`. |
| `speakers` | No | List of speakers, each with `name` and `email`. |
| `description` | No | Long description, shown in the talk metadata. |
| `subtitle` | No | Short subtitle. |
| `flags` | No | Hash of boolean talk flags. The tutorial sets `can_inject` on the second talk. |

!!! warning "Use the room mapping"

    The YAML parser currently fails for the string form `room: main` with an
    `event__object` error. Use the mapping form shown in the tutorial
    schedule.

The tutorial schedule uses `starttime` and `length_minutes` for every talk.
The second talk starts at 13:15 and the workshop talk at 14:00. The
quickstart talk keeps its 13:00 start and its `quickstart-talk` ID.

The event-level `timezone` and the recording filename timezone must agree.
The lab sets `file_timezone` to UTC and the tutorial schedule says UTC. If
you change one, change the other or detection will search in the wrong time
window.

### Stable IDs and slugs

The `id` field is the stable upstream identifier. `sreview-import` matches
talks by that ID; if it changes, the import treats the talk as new. The old
talk is then absent from the schedule. If it is still in
`waiting_for_files`, the import moves it to `ignored`; if it has progressed,
it is left alone.

If `id` is omitted, the slug is used. If the slug is omitted too, it is
generated from the title. Changing a title without keeping an `id` or slug
therefore creates a new talk and ignores the old one.

The tutorial schedule keeps explicit IDs for all three talks and for both
tracks. The `slug` controls the output filename; the `id` controls
re-import identity.

### Rooms, tracks, and speakers

A room is matched by its `name`. The room name must match the room part of
the recording filename. The tutorial adds a `workshop` room next to `main`.

Tracks are independent of rooms. A talk can have a track while another talk
in the same room has none, and a track can span rooms. The tutorial gives
the main-room second talk the `main` track and the workshop talk the
`workshop` track. Those names happen to match the room names, but the
objects are separate.

Speakers are attached to talks through the `speakers_talks` table. The
tutorial uses Sammy for both main-room talks and adds Alex and Wendy.

!!! note "Speaker re-import limitation"

    The YAML parser does not currently expose a stable speaker ID. Each
    import adds new speaker rows even when the name and email already exist.
    The talk's speaker links use the newest rows, so the talk metadata is
    correct, but the `speakers` table can contain duplicate names. Import the
    tutorial schedule once, or expect the speaker table to grow on re-import.
    Talks, rooms, and tracks do not have this problem because they have
    stable identifiers.

## Import the tutorial schedule

Copy the tutorial schedule over the lab schedule, then import it:

```bash
cp docs/examples/tutorial/schedule.yaml \
  docs/examples/quickstart/quickstart-lab/schedule.yaml
docker compose exec worker sreview-import
```

The command has no normal output. The existing `testevent`, the `main` room,
and the quickstart talk are updated in place. The workshop room, the two new
talks, the tracks, and the new speakers are created.

Inspect the result:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name from events;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name, altname, outputname from rooms order by id;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name, email from tracks order by id;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, starttime, endtime, state, flags from talks order by starttime;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select name, event, room, state from talk_list order by starttime;"
```

Expected talks:

```text
 id |       title       |        starttime       |      state        |        flags
----+-------------------+------------------------+-------------------+----------------------
  1 | A quickstart talk | 2026-06-01 13:00:00+00 | waiting_for_files |
  2 | A second talk     | 2026-06-01 13:15:00+00 | waiting_for_files | {"can_inject": true}
  3 | A workshop talk   | 2026-06-01 14:00:00+00 | waiting_for_files |
```

The rooms are `main` and `workshop`; the tracks are `main` and `workshop`;
the event remains `testevent`. The talks are waiting because no recordings
have been detected for these times yet. Chapter 5 adds the recordings and
runs detection.

The overview at `/overview` lists the three talks. The second main talk and
the workshop talk do not have a matching recording yet; they stay in
`waiting_for_files` until chapter 5 adds the files.

The `speakers` table grows as described in the warning. The talk's speaker
list is still correct; do not use the number of rows in `speakers` as a
check of how many people are in the event.

## Re-import and idempotency

Run the same import again:

```bash
docker compose exec worker sreview-import
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select count(*) from talks;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select count(*) from rooms;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select count(*) from tracks;"
```

The talk, room, and track counts stay at 3, 2, and 2. The import updates the
existing objects because their IDs, names, and track IDs are stable. The
speaker rows grow; that is the limitation described above.

If a talk is removed from the schedule, the next import marks it `ignored`
only while it is still in or before `waiting_for_files`. A talk that has
already been detected, cut, reviewed, or published is left alone. If the
talk reappears in a later schedule, it is moved back to
`waiting_for_files`.

## Other formats

The other parsers read the same logical objects but have different syntax
and options:

- **Pentabarf XML** (`penta`) uses the conference management XML format.
  See [Import a Pentabarf XML schedule](../how-to/pentabarf-import.md).
- **Wafer** (`wafer`) uses the Wafer schedule format. See
  [Import a Wafer schedule](../how-to/wafer-import.md).
- **iCalendar** (`ics`) uses an ICS export; its filtering support is
  parser-specific.
- **Multi** (`multi`) combines schedules from several sources.
- **Filtered** (`filtered`) wraps another parser and filters its talks.

The lab is configured for YAML. Switching format means changing
`schedule_format` and `schedule_options`; the active event and the imported
event names still need to agree. The [Reference](../reference/index.md) will
document each parser's options and fields.

The YAML parser ignores fields it does not implement. In particular,
`filtered` is not a YAML filtering field; use the filtered parser when you
need filtering. Speaker `id` values are also not used by the YAML parser at
the moment.

## Exercise

1. Copy the tutorial schedule over the lab schedule and import it.
2. Confirm the event, two rooms, two tracks, and three talks.
3. Check the start and end times and the `can_inject` flag on the second
   talk.
4. Open `/overview` and find all three talks.
5. Re-import and confirm that the talk, room, and track counts do not
   change. Expect the speaker table to grow.
6. Optional: change a talk title while keeping its `id`, import, and confirm
   that the talk is updated rather than duplicated.

## Checkpoint

You should be able to show:

- one event, `testevent`;
- rooms `main` and `workshop`;
- tracks `main` and `workshop`;
- talks at 13:00, 13:15, and 14:00, all `waiting_for_files`;
- `{"can_inject": true}` on **A second talk**;
- the three talks in the overview;
- stable talk and track counts after a re-import.

## If it went wrong

### The import reports `event__object`

The YAML uses the string form of `room`. Change it to the mapping form:

```yaml
room:
  name: main
  altname: main
  outputname: main
```

### The import reports a parse error for a start time

Use `YYYY-MM-DD HH:MM`, with minutes. The YAML parser has minute precision;
it does not accept seconds in this form.

### The talks do not appear in the overview

Check the configured event and the imported event:

```bash
docker compose exec worker sreview-config --get=event
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select name from events;"
```

They must be the same name. The tutorial uses `testevent`.

### The import has no output

That is normal. Query the `talks`, `rooms`, and `tracks` tables to see the
result.

### There are duplicate speaker names

This is the YAML speaker-ID limitation. The talk's speaker links are still
correct; the extra rows are orphans. Do not re-import repeatedly to try to
clean them up.

### A talk disappeared after an import

The import treats the schedule as the complete event. If a talk is absent
and is still in `waiting_for_files`, it is marked `ignored`. A talk that has
already progressed is not changed. Re-add it to the schedule or use the
administration workflow to recover it.

### A changed title created a new talk

The talk lost its stable `id` or `slug`. Keep the `id` (or at least the
slug) when editing titles. The old talk is ignored if it was still waiting.

## What you learned

- The schedule supplies talk times and metadata; detection depends on them.
- `sreview-import` supports YAML, Pentabarf XML, Wafer, ICS, and wrapper
  parsers.
- The YAML format uses stable `id` and `slug` values, room and track
  mappings, speakers, descriptions, and flags.
- Talks, rooms, and tracks are updated in place on re-import; speaker rows
  are not because the YAML parser has no stable speaker ID.
- A talk removed from the schedule is ignored only while it is still
  waiting; a talk that progressed is left alone.
- The tutorial now has a second room and more talks for the later chapters.

## Next

[Chapter 5: Add recordings and run detection](05-recordings-detection.md)
adds recordings for the new talks and runs `sreview-detect`. The
[quickstart](../quickstart/docker.md) shows the detect command if you want to
run it outside the tutorial.

Keep the lab and the imported schedule for the next chapter.
