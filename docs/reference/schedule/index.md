# Schedule formats

**Audience:** event organisers and administrators who prepare a schedule for
`sreview-import`.

`sreview-import` reads a schedule through the parser named by
`schedule_format`. The parser-specific options are passed in
`schedule_options`; most parsers use a `url` option that accepts an
`http(s)://` URL or a `file://` URL.

## Input formats

| `schedule_format` | Parser | Notes |
|---|---|---|
| `yaml` | `SReview::Schedule::Yaml` | SReview-specific format for simple machine-readable schedules. No known implementation writes it. Use Pentabarf or Wafer when exporting from a known conference management system. See the [YAML schedule format](yaml.md). |
| `penta` | `SReview::Schedule::Penta` | [Pentabarf XML](penta.md), a very common conference schedule format produced by most conference management systems. This is the preferred format for schedule exports. |
| `wafer` | `SReview::Schedule::Wafer` | The [Wafer variant of Pentabarf XML](wafer.md). It has a few peculiarities that cause minor incompatibilities with general Pentabarf; the Wafer parser accounts for them. The differences are slight. |
| `ics` | `SReview::Schedule::Ics` | ICS calendar input. The parser file exists in `lib/SReview/Schedule/Ics.pm`, but it is widely untested and unlikely to work; patches are welcome. Known QA issues include time zones, stable talk identification, and per-talk metadata. |

The YAML, Pentabarf, and Wafer formats are documented in detail on their
own pages. They use the same import model: one or more events, each with
talks, rooms, tracks, and speakers. The ICS parser is not documented here
because its code is widely untested and unlikely to work.

## Metaparsers

`multi` and `filtered` are metaparsers: they wrap one of the input parsers
rather than reading a schedule format themselves.

| `schedule_format` | Parser | Purpose |
|---|---|---|
| `multi` | `SReview::Schedule::Multi` | Creates additional copies of each event or talk with configurable prefixes, suffixes, and talk options. Use it when multiple things must be done per talk; for example, an introductory video that is reviewed separately from the main recording can be represented as a second copy of every talk. |
| `filtered` | `SReview::Schedule::Filtered` | Wraps another parser and filters its talks by matching talk attributes. Currently fails before importing; see the bug below. |

Metaparsers are configured with a base parser and its options, plus their own
wrapper-specific options. They are a separate layer from the input formats;
do not treat them as competing file formats.

`SReview::Schedule::WithShadow::_load_events` calls `$self->eventtype`, but
`WithShadow` defines the attribute as `event_type`. `Filtered` inherits that
method, so it dies before reading the base schedule. `Multi` overrides
`_load_events` and uses the correct accessor, so it is not affected.

!!! bug "The `filtered` metaparser cannot load a schedule"

    `WithShadow::_load_events` should call `$self->event_type`. The `filtered`
    parser currently dies with `Can't locate object method "eventtype"` before
    importing any event.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/54)

## Writing a custom parser

If an event's schedule cannot be exported as Pentabarf XML or Wafer, a custom
parser can be written. `sreview-import` uses a pull-based API: it asks a
parser for events and then pulls the talk attributes it needs. The base
classes provide the object model and default stubs for every attribute, so a
new parser only needs to implement the fields its format can provide. See
[add a schedule parser](../../developer/extension-recipes.md#add-a-schedule-parser)
for a complete worked example and the
[Schedule API](../../developer/internal-api/schedule/index.md) for the base
classes.

## Import model

`sreview-import` creates or updates:

- events, matched by name;
- rooms, matched by name;
- tracks, matched by upstream ID when provided;
- speakers, matched by upstream ID and event when provided;
- talks, matched by upstream ID within the event.

When a talk disappears from the schedule, it is marked `ignored` if it is
still in or before `waiting_for_files`; importing it again restores it to
`waiting_for_files`. Events themselves are not removed.

Stable upstream IDs are what make re-import idempotent. A talk's `id` is used
as its upstream ID. If it is omitted, the slug is used; if the slug is also
omitted, it is generated from the title. Changing a title or slug without a
stable `id` can therefore make the importer treat the talk as new. The same
applies to tracks.

!!! bug "YAML speaker IDs are not supported"

    A stable speaker `id` is intended so re-import can update existing rows,
    but the YAML parser currently ignores it and inserts new rows.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/29)

## See also

- [Import a schedule](../../how-to/import-schedule.md)
- [YAML schedule format](yaml.md)
- [`sreview-import`](../cli/sreview-import.md)
- [Configuration sources and precedence](../configuration/index.md)
- [Configuration options](../configuration/all-options.md)
- [Tutorial chapter 4: Import a schedule](../../tutorial/04-import-schedule.md)
