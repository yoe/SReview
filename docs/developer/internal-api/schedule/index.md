# Schedule API

**Audience:** developers who write or modify SReview schedule parsers.

The schedule API is a pull-based object model used by `sreview-import`. A
parser returns events, each event returns talks, and each talk exposes rooms,
tracks, speakers, times, titles, flags, and stable upstream IDs.

The parser class is selected from `schedule_format`:

```perl
my $class = 'SReview::Schedule::' . ucfirst($format);
```

The parser is constructed with the values from `schedule_options`. The base
class requires `url`; its `_get_raw` method reads a local `file://` path or an
HTTP(S) URL and caches the result.

## Object model

| Object | Documentation |
|---|---|
| Parser | [`SReview::Schedule::Base`](base.md) |
| Event | [`SReview::Schedule::Base::Event`](event.md) |
| Talk | [`SReview::Schedule::Base::Talk`](talk.md) |
| Room | [`SReview::Schedule::Base::Room`](room.md) |
| Track | [`SReview::Schedule::Base::Track`](track.md) |
| Speaker | [`SReview::Schedule::Base::Speaker`](speaker.md) |

Most attributes are lazy. A parser implements `_load_<attribute>` only for
the fields its format provides. The base classes supply defaults for optional
fields.

## Type attributes

The parser exposes these class-name attributes:

- `event_type`
- `talk_type`
- `room_type`
- `track_type`
- `speaker_type`

The base implementations return the corresponding
`SReview::Schedule::Base::*` class. A parser can override any of them to use a
subclass. This is why parser code should create objects through the chain
`$self->event_object->root_object->*_type` rather than hard-coding a class.

## Import contract

`sreview-import` matches:

- events by name;
- rooms by name;
- tracks by upstream ID;
- speakers by upstream ID and event;
- talks by upstream ID within the event.

Stable upstream IDs make a re-import an update rather than a new row. A talk
that disappears from the schedule is marked `ignored` while it is still in or
before `waiting_for_files`; importing it again restores it.

Parsers return objects. They do not write to the database.

## Writing a parser

See [add a schedule parser](../../extension-recipes.md#add-a-schedule-parser)
for a complete worked example based on JSON.

## See also

- [`SReview::Schedule::Base`](base.md)
- [`SReview::Schedule::Base::Event`](event.md)
- [`SReview::Schedule::Base::Talk`](talk.md)
- [`SReview::Schedule::Base::Room`](room.md)
- [`SReview::Schedule::Base::Track`](track.md)
- [`SReview::Schedule::Base::Speaker`](speaker.md)
- [Schedule formats](../../../reference/schedule/index.md)
- [Import a schedule](../../../how-to/import-schedule.md)
- [Add a schedule parser](../../extension-recipes.md#add-a-schedule-parser)
- [Internal API overview](../index.md)
- [Architecture and module map](../../architecture.md)
