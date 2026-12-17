# Extension recipes

**Audience:** developers who add behaviour to SReview without changing the
core state scripts.

Each recipe names the extension point, the configuration, the file-access
rule, and the tests that cover it.

## Add a state action

**Goal:** run a custom command when a talk reaches a particular state.

Use this when a talk needs work that no built-in state script performs, such
as publishing to a local catalogue, generating an extra artefact, or calling
an external service.

### How the dispatcher finds the action

`sreview-dispatch` reads the `state_actions` hash. A key is a talk state and
its value is a command. For each loop it selects talks that:

- are in a state present in `state_actions`;
- have progress `waiting`;
- belong to the configured `event`;
- match `dispatch_require_flags` and `dispatch_ignore_flags`, when set;
- fit within `query_limit`.

For each selected talk, the dispatcher sets progress to `scheduled`, renders
the command as a Mojo::Template, and runs it. The command can use these
variables:

| Variable | Value |
|---|---|
| `$talkid` | The database ID of the talk. |
| `$room` | The room name. |
| `$length` | The scheduled talk length in seconds. |
| `$output_dir` | The `script_output` directory. |

The dispatcher runs the rendered command through the shell. Quote paths and
arguments that may contain spaces or shell metacharacters.

When `sreview-dispatch` runs the action directly, it does not inspect the
command's exit status. When a DRM such as Grid Engine, Slurm, or Kubernetes
runs the action, the dispatcher submits a job and only sees the submission
command's status, not the job's exit status. An action therefore cannot rely
on its exit status to tell SReview that it succeeded or failed; it must
update the talk's progress in the database.

### Use the Files API, never direct paths

!!! warning "Do not open collection paths directly"

    Never open a path under `inputglob`, `pubdir`, `outputdir`, or an extra
    collection directly. Use [`SReview::Files::Factory`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3AFactory)
    to obtain the collection, then use the collection and file objects it
    returns.

Direct access only works for the `direct` backend. It breaks S3, SFTP, and
HTTP collections, and it bypasses the relative-name contract that lets
different hosts use different storage backends. The `filename` property is
the only local path an action should pass to a media tool; for a remote
backend it may be a downloaded temporary file.

The normal pattern is:

```perl
use SReview::Config::Common;
use SReview::Files::Factory;

my $config = SReview::Config::Common::setup;
my $output = SReview::Files::Factory->create(
    'output',
    $config->get('outputdir'),
);
```

Use the collection name that matches your work:

| Collection | Base value |
|---|---|
| `input` | `$config->get('inputglob')` |
| `intermediate` | `$config->get('pubdir')` |
| `output` | `$config->get('outputdir')` |
| extra collection | The entry for that collection in `extra_collections` |

Collection methods include `children`, `get_file`, `add_file`, `has_file`,
and `delete_files`. File objects provide `relname`, `filename`, `basepath`,
`store_file`, and `delete`. See
[Files and collections](../reference/files/index.md) and the
[internal API overview](internal-api/index.md#files-and-collections).

### Example action script

This example writes a marker file through the output collection. Replace the
marker with the real work; keep the collection and file handling.

```perl
#!/usr/bin/perl
use strict;
use warnings;

use SReview::Config::Common;
use SReview::Files::Factory;
use SReview::Talk;

my $talkid = shift @ARGV or die "usage: $0 <talkid>\n";
my $config = SReview::Config::Common::setup;
my $talk = SReview::Talk->new(talkid => $talkid);
my $state = "" . $talk->state;

my $output = SReview::Files::Factory->create(
    'output',
    $config->get('outputdir'),
);

my $marker = $output->add_file(
    relname => $talk->relative_name . '.action-ran',
);

open my $fh, '>', $marker->filename
    or die "could not write " . $marker->filename . ": $!\n";
print {$fh} "state action ran for talk $talkid\n";
close $fh or die "could not close " . $marker->filename . ": $!\n";

$marker->store_file;
$talk->state_done($state);
```

`state_done` sets progress to `done` only if the talk is still in the same
state. That avoids marking a talk done after it has moved on.

To read an existing file, obtain it by its collection-relative name:

```perl
my $input = SReview::Files::Factory->create(
    'intermediate',
    $config->get('pubdir'),
);
my $file = $input->get_file(relname => $relname);
open my $in, '<', $file->filename or die "could not read $relname: $!\n";
```

`$relname` is the name stored in the database or returned by a collection
listing. Do not build it from an absolute filesystem path.

### Report progress while running

A long-running action can update the talk's `perc`, `current_step`, and
`total_steps` values while it works. `sreview-transcode` is currently the
only command that does this. The intention is to add similar reporting to
other commands where possible.

An action that cannot provide meaningful progress information does not need
to report any; setting progress to `done` or `failed` at the end is
sufficient.

### Handle failure

If the work fails, set progress to `failed`. A non-zero exit status is useful
to the surrounding scheduler or operator, but SReview does not use it to
update the talk. The dispatcher does not do this for you.

```perl
eval {
    # Do the work here.
    1;
} or do {
    my $error = $@ || "unknown error\n";
    warn $error;
    $talk->set_state($state, 'failed');
    exit 1;
};
```

### Configure the action

Add the action to `/etc/sreview/config.pm` or to the configuration file used
by the dispatcher you are testing:

```perl
$state_actions->{syncing} =
    '/usr/local/bin/sreview-example-action <%== $talkid %>';
```

Keep the other entries. Assigning a new hash would replace the built-in
actions. The command must be executable by the user that runs the dispatcher.

If the action should ship with SReview, consider updating the `state_actions`
default in `lib/SReview/Config/Common.pm` so it is available without local
configuration.

### Add a new state

If the action needs a state that does not exist yet:

1. add the state to `lib/SReview/Talk/State.pm` in the correct order;
2. add the database enum value using the
   [database migration guide](database-migrations.md);
3. add the `state_actions` entry;
4. update `docs/reference/state-machine.md` and
   `docs/reference/database/schema.md`.

The enum order matters. `state_next` derives the next state from
`enum_range`, and comparisons such as "before preview" depend on the order.
Inserting a state in the middle changes transitions for existing talks.

### Test the action

Use a disposable database and a single dispatcher. Put a talk in the chosen
state with progress `waiting`, register the action, and run the dispatcher.
Confirm that:

- the action ran and produced its output;
- the talk's progress became `done`;
- the next dispatcher loop advanced the state.

Then configure a deliberately failing action and confirm that progress
becomes `failed` and the talk does not advance.

The tested example used `syncing`:

- a talk in `syncing` with progress `waiting` ran the action, wrote the
  marker through the output collection, and advanced to `done`;
- a failing action left the talk in `syncing` with progress `failed`.

### Caveats

- Neither the dispatcher nor a DRM reports the action's exit status to
  SReview. Always set progress from the action.
- Make the action idempotent; a retry can run it again.
- Use one dispatcher for this exercise. For multiple dispatchers, see
  [Configure multiple dispatchers without a DRM](../how-to/multiple-dispatchers.md).
- Use absolute paths in `state_actions` and quote them correctly.
- Do not change the state directly from the action. Set progress and let the
  dispatcher advance the state.
- Do not open media paths directly. Use the Files API described above.

## Add a schedule parser

**Goal:** import a schedule format that SReview does not support.

`sreview-import` loads `SReview::Schedule::<Format>`, where `<Format>` is the
capitalised value of `schedule_format`. A parser subclasses
`SReview::Schedule::Base` and returns event and talk objects. The importer
pulls data from those objects; the parser does not write to the database.

### The parser contract

A parser is constructed with the values from `schedule_options`. The base
class requires `url`, and its `_get_raw` helper reads that URL as a local
`file://` path or as an HTTP(S) URL.

The importer pulls these objects and attributes:

| Object | Attributes the importer uses |
|---|---|
| Parser | `events` |
| Event | `name`, `timezone`, `talks` |
| Talk | `title`, `subtitle`, `description`, `starttime`, `endtime`, `room`, `track`, `speakers`, `slug`, `upstreamid`, `flags`, `extra_data` |
| Room | `name`, `altname`, `outputname` |
| Track | `name`, `email`, `upstreamid` |
| Speaker | `name`, `email`, `upstreamid` |

Attributes are lazy. Each `_load_<attribute>` method runs only when the
importer asks for that attribute. The base classes provide defaults for
optional fields, so a parser only implements what its format provides.

The base classes also expose type attributes:

- `event_type`
- `talk_type`
- `room_type`
- `track_type`
- `speaker_type`

Each returns a class name. The base implementations return the corresponding
`SReview::Schedule::Base::*` class, but a parser can override any of them to
use a subclass. This is why the examples below create objects through:

```perl
$self->event_object->root_object->room_type->new(...)
```

rather than calling `SReview::Schedule::Base::Room->new(...)` directly.
`$self` is the talk, `event_object` is its event, and `root_object` is the
parser that owns the type attributes. The chain asks the parser which room
class to use, so replacing the room implementation in one place affects every
talk.

### The example format

The example uses JSON because the mapping is easy to see. It has one event,
one room, one track, one speaker, and two talks:

```json
{
  "event": "ExampleConf 2026",
  "timezone": "Europe/Brussels",
  "talks": [
    {
      "id": "talk-1",
      "title": "Opening talk",
      "subtitle": "Welcome",
      "description": "An example talk.",
      "room": {"name": "Main", "altname": "main", "outputname": "main"},
      "track": {"id": "plenary", "name": "Plenary", "email": "plenary@example.org"},
      "start": "2026-05-01T10:00:00+02:00",
      "end": "2026-05-01T10:30:00+02:00",
      "speakers": [
        {"id": "sammy", "name": "Sammy Speaker", "email": "sammy@example.org"}
      ],
      "flags": {"can_inject": true}
    },
    {
      "id": "talk-2",
      "title": "Second talk",
      "room": {"name": "Main"},
      "start": "2026-05-01T11:00:00+02:00",
      "end": "2026-05-01T11:30:00+02:00",
      "speakers": []
    }
  ]
}
```

### Step 1: the parser class

Start with the parser. It reads and decodes the JSON, then returns one event
object:

```perl
package SReview::Schedule::Example;

use Moose;
use Mojo::JSON qw/decode_json/;

extends 'SReview::Schedule::Base';

sub _load_event_type { return 'SReview::Schedule::Example::Event'; }
sub _load_talk_type { return 'SReview::Schedule::Example::Talk'; }

sub _load_events {
    my $self = shift;
    my $data = decode_json($self->_get_raw);
    return [ $self->event_type->new(root_object => $self, data => $data) ];
}
```

`_get_raw` is inherited from the base class. It reads the `url` passed through
`schedule_options`, downloads it when necessary, and caches the result on the
parser object.

The two `_load_*_type` overrides tell the base event and talk code which
classes to create. `_load_events` returns an array reference because a parser
may return several events. This example format has one.

### Step 2: the event class

The event class holds the decoded event data and describes its talks:

```perl
package SReview::Schedule::Example::Event;

use Moose;
use DateTime::TimeZone;

extends 'SReview::Schedule::Base::Event';

has 'data' => (
    is => 'ro',
    isa => 'HashRef',
    required => 1,
);

sub _load_name { return shift->data->{event}; }

sub _load_timezone {
    my $self = shift;
    return DateTime::TimeZone->new(name => $self->data->{timezone} // 'local');
}

sub _load_talks {
    my $self = shift;
    my $talks = $self->data->{talks} // [];
    return [ map {
        $self->root_object->talk_type->new(
            event_object => $self,
            data => $_,
        );
    } @$talks ];
}
```

`data` is the event hash from the JSON document. `_load_name` and
`_load_timezone` expose two fields from it.

`_load_talks` maps each talk hash to a talk object. The map uses
`$self->root_object->talk_type`, not a hard-coded class: the event asks its
parser which talk class to instantiate. `event_object => $self` gives each
talk a back-reference to its event, which the talk uses when it creates its
room, track, and speakers.

### Step 3: the talk class and simple fields

The talk class starts with the fields that do not need other objects:

```perl
package SReview::Schedule::Example::Talk;

use Moose;
use DateTime::Format::ISO8601;

extends 'SReview::Schedule::Base::Talk';

has 'data' => (
    is => 'ro',
    isa => 'HashRef',
    required => 1,
);

sub _load_title { return shift->data->{title}; }
sub _load_subtitle { return shift->data->{subtitle}; }
sub _load_description { return shift->data->{description}; }

sub _load_upstreamid {
    my $self = shift;
    return $self->data->{id} if defined($self->data->{id});
    return $self->SUPER::_load_upstreamid;
}

sub _load_slug {
    my $self = shift;
    return $self->data->{slug} if defined($self->data->{slug});
    return $self->SUPER::_load_slug;
}

sub _load_starttime {
    return DateTime::Format::ISO8601->parse_datetime(shift->data->{start});
}

sub _load_endtime {
    return DateTime::Format::ISO8601->parse_datetime(shift->data->{end});
}
```

The `id` field becomes `upstreamid`. A stable upstream ID lets the importer
update an existing talk instead of creating a new one on every import. If the
format has a separate slug field, `_load_slug` uses it; otherwise it delegates
to the base class, which derives a slug from the title.

The start and end values include an explicit timezone offset, so
`DateTime::Format::ISO8601` produces `DateTime` objects with the right zone.
The importer formats those objects for PostgreSQL.

### Step 4: rooms, tracks, and speakers

The remaining talk methods create the related objects:

```perl
sub _load_room {
    my $self = shift;
    my $room = $self->data->{room};
    return $self->event_object->root_object->room_type->new(
        event_object => $self->event_object,
        name => $room->{name},
        altname => $room->{altname},
        outputname => $room->{outputname},
    );
}

sub _load_track {
    my $self = shift;
    my $track = $self->data->{track};
    return undef unless defined($track);
    return $self->event_object->root_object->track_type->new(
        talk_object => $self,
        name => $track->{name},
        email => $track->{email},
        upstreamid => $track->{id},
    );
}

sub _load_speakers {
    my $self = shift;
    my $speakers = $self->data->{speakers} // [];
    return [ map {
        $self->event_object->root_object->speaker_type->new(
            talk_object => $self,
            name => $_->{name},
            email => $_->{email},
            upstreamid => $_->{id},
        );
    } @$speakers ];
}
```

These methods follow the same type-indirection pattern:

- `room_type` creates the room class chosen by the parser;
- `track_type` creates the track class;
- `speaker_type` creates the speaker class.

The base room, track, and speaker classes already accept the constructor
attributes used here, so this parser does not need subclasses for them. A
parser with extra fields can override the corresponding `_load_*_type` method
and provide subclasses.

The track and speaker objects need a `talk_object` back-reference. The talk
creates them lazily, so there is no circular construction problem: the talk
already exists when its `_load_track` or `_load_speakers` method runs. A talk
with no track returns `undef`; an empty speaker list returns an empty array.

### Step 5: flags

Flags are a boolean hash:

```perl
sub _load_flags {
    my $self = shift;
    my $flags = $self->data->{flags};
    return undef unless defined($flags);
    return { map { $_ => ($flags->{$_} ? 1 : 0) } keys %$flags };
}
```

The conversion to `1` and `0` matches the `HashRef[Bool]` type on the base
class. The importer later converts those values into JSON booleans for the
`talks.flags` column.

### Complete example

Put all the pieces in `lib/SReview/Schedule/Example.pm`:

```perl
package SReview::Schedule::Example;

use Moose;
use Mojo::JSON qw/decode_json/;

extends 'SReview::Schedule::Base';

sub _load_event_type { return 'SReview::Schedule::Example::Event'; }
sub _load_talk_type { return 'SReview::Schedule::Example::Talk'; }

sub _load_events {
    my $self = shift;
    my $data = decode_json($self->_get_raw);
    return [ $self->event_type->new(root_object => $self, data => $data) ];
}

no Moose;

package SReview::Schedule::Example::Event;

use Moose;
use DateTime::TimeZone;

extends 'SReview::Schedule::Base::Event';

has 'data' => (
    is => 'ro',
    isa => 'HashRef',
    required => 1,
);

sub _load_name { return shift->data->{event}; }

sub _load_timezone {
    my $self = shift;
    return DateTime::TimeZone->new(name => $self->data->{timezone} // 'local');
}

sub _load_talks {
    my $self = shift;
    my $talks = $self->data->{talks} // [];
    return [ map {
        $self->root_object->talk_type->new(
            event_object => $self,
            data => $_,
        );
    } @$talks ];
}

no Moose;

package SReview::Schedule::Example::Talk;

use Moose;
use DateTime::Format::ISO8601;

extends 'SReview::Schedule::Base::Talk';

has 'data' => (
    is => 'ro',
    isa => 'HashRef',
    required => 1,
);

sub _load_title { return shift->data->{title}; }
sub _load_subtitle { return shift->data->{subtitle}; }
sub _load_description { return shift->data->{description}; }

sub _load_upstreamid {
    my $self = shift;
    return $self->data->{id} if defined($self->data->{id});
    return $self->SUPER::_load_upstreamid;
}

sub _load_slug {
    my $self = shift;
    return $self->data->{slug} if defined($self->data->{slug});
    return $self->SUPER::_load_slug;
}

sub _load_starttime {
    return DateTime::Format::ISO8601->parse_datetime(shift->data->{start});
}

sub _load_endtime {
    return DateTime::Format::ISO8601->parse_datetime(shift->data->{end});
}

sub _load_room {
    my $self = shift;
    my $room = $self->data->{room};
    return $self->event_object->root_object->room_type->new(
        event_object => $self->event_object,
        name => $room->{name},
        altname => $room->{altname},
        outputname => $room->{outputname},
    );
}

sub _load_track {
    my $self = shift;
    my $track = $self->data->{track};
    return undef unless defined($track);
    return $self->event_object->root_object->track_type->new(
        talk_object => $self,
        name => $track->{name},
        email => $track->{email},
        upstreamid => $track->{id},
    );
}

sub _load_speakers {
    my $self = shift;
    my $speakers = $self->data->{speakers} // [];
    return [ map {
        $self->event_object->root_object->speaker_type->new(
            talk_object => $self,
            name => $_->{name},
            email => $_->{email},
            upstreamid => $_->{id},
        );
    } @$speakers ];
}

sub _load_flags {
    my $self = shift;
    my $flags = $self->data->{flags};
    return undef unless defined($flags);
    return { map { $_ => ($flags->{$_} ? 1 : 0) } keys %$flags };
}

no Moose;

1;
```

### Register and run

Add the format to the configuration:

```perl
$schedule_format = 'example';
$schedule_options = {
    url => 'file:///etc/sreview/example-schedule.json',
};
```

Then run the importer:

```bash
sreview-import
```

The parser name is derived from `schedule_format`; no separate registration is
needed. Add parser POD and a reference page if the format is generally useful.

### Stable identities

The importer matches:

- events by name;
- rooms by name;
- tracks by upstream ID;
- speakers by upstream ID and event;
- talks by upstream ID within the event.

Set stable `id` fields for talks, tracks, and speakers. A missing speaker ID
causes the importer to create another speaker row on every run. A missing talk
ID falls back to the slug and can create a new talk after a title or slug
change. A talk that disappears from the schedule is marked `ignored` while it
is still in or before `waiting_for_files`; importing it again restores it.

### Test the parser

Use a disposable database and a temporary configuration:

```bash
createdb sreview-test
perl -Ilib scripts/sreview-config --action=initdb \
  --set="dbistring=dbi:Pg:dbname=sreview-test"
SREVIEW_WDIR=/path/to/test-config perl -Ilib scripts/sreview-import
```

A test configuration points at the fixture:

```perl
$dbistring = 'dbi:Pg:dbname=sreview-test';
$schedule_format = 'example';
$schedule_options = {
    url => 'file:///path/to/example-schedule.json',
};
```

Verify the event, room, track, speaker, talk, flags, and start/end times. Run
the importer again and confirm the row counts do not change. Remove one talk
from the fixture, import again, and confirm it is `ignored` rather than
deleted.

Add a parser test modeled on `t/130-schedule.t`:

```perl
use Test::More;
use_ok("SReview::Schedule::Example");

my $parser = SReview::Schedule::Example->new(
    url => "file://./t/example-schedule.json",
);
my $event = $parser->events->[0];
is($event->name, "ExampleConf 2026", "event name");
is(scalar(@{$event->talks}), 2, "two talks");
is($event->talks->[0]->title, "Opening talk", "first talk title");
done_testing;
```

### Caveats

- Parsers return objects; they do not write to the database.
- Use stable upstream IDs for idempotent re-imports.
- Times must carry a timezone or be interpreted against the event timezone.
- Optional fields can use the base-class defaults.
- Do not confuse an input-format parser with the `multi` or `filtered`
  metaparsers, which wrap another parser.

## See also

- [Architecture and module map](architecture.md)
- [Schedule formats](../reference/schedule/index.md)
- [Schedule API](internal-api/schedule/index.md)
- [Import a schedule](../how-to/import-schedule.md)
- [`sreview-import`](../reference/cli/sreview-import.md)
- [`SReview::Schedule::Base`](internal-api/schedule/base.md)
- [`sreview-dispatch`](../reference/cli/sreview-dispatch.md)
- [State machine](../reference/state-machine.md)
- [Database migrations](database-migrations.md)
- [Files and collections](../reference/files/index.md)
- [Internal API overview](internal-api/index.md#files-and-collections)
- [`SReview::Files::Factory`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3AFactory)
- [`SReview::Files::Collection::Base`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3ACollection%3A%3ABase)
- [`SReview::Files::Access::Base`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3AAccess%3A%3ABase)
- [`SReview::Talk`](https://metacpan.org/pod/SReview%3A%3ATalk)
- [Configure multiple dispatchers without a DRM](../how-to/multiple-dispatchers.md)
- [Set up a Grid Engine DRM](../how-to/gridengine-drm.md)
