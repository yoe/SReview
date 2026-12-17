# Dispatch and scheduling configuration

**Audience:** administrators who run `sreview-dispatch` and `sreview-import`.

Dispatch configuration decides which event an instance serves, which states it
handles, how many jobs it claims, and when a talk advances. Scheduling
configuration decides how a schedule file is parsed.

## Event

```perl
$event = 'myconf';
```

`sreview-dispatch` and `sreview-web` use this to select their event. Other
components do not read it, so it only needs to match between those two.

## State actions

`state_actions` maps a talk state to a shell command:

```perl
$state_actions = {
    cutting  => 'sreview-cut <%== $talkid %>',
    generating_previews => '...',
    transcoding => 'sreview-transcode <%== $talkid %>',
};
```

The command is rendered through Mojo::Template. Available variables:

| Variable | Value |
|---|---|
| `$talkid` | Talk database ID. |
| `$room` | Room name. |
| `$length` | Scheduled length. |
| `$output_dir` | Value of `script_output`. |

The dispatcher runs the command through the shell. Quote paths and arguments
if they can contain spaces or shell metacharacters.

A state absent from the map is ignored. This lets hosts specialise: a
transcode-only dispatcher can map only `transcoding`. Omitting a state also
means no command runs for talks waiting in it.

Setting `state_actions` replaces the whole map; there is no per-key merge with
the default.

!!! warning "Command failures are not detected"

    The dispatcher sets progress to `scheduled` before running the command.
    If the command cannot start at all, progress stays `scheduled`. If the
    script starts and sets its own progress to `running`, a later failure
    leaves it `running`. The dispatcher does not check the exit status or
    move the talk on.

## Query limit

```perl
$query_limit = 1;
```

This is the maximum number of jobs claimed per dispatcher loop.

- Without an external scheduler: set `1`, and run one dispatcher per worker
  core.
- With Grid Engine, Slurm, Kubernetes, or another scheduler: set `0` and run
  one dispatcher for the network.

`0` means no limit.

## Flag selection

```perl
$dispatch_require_flags = ['repair'];
$dispatch_ignore_flags = ['hold'];
```

A talk must have all required flags and none of the ignored flags to be
handled by that dispatcher. This is useful for a second, specialised
dispatcher that repairs a subset of talks without disturbing normal work.

## Script output

```perl
$script_output = '/srv/sreview/script-output';
```

The directory used by the default state commands for stdout and stderr files.
Keep it writable by the `sreview` user and monitor its size.

## Publishing checks

```perl
$published_headers = {
    _code => 200,
};
$eventurl_format = 'https://event.example.org/talks/<%== $talk->slug %>';
```

When both are set, the dispatcher sends a HEAD request to the talk's event URL
while it is in `publishing` or `removing`, and advances only when the response
matches.

- `_code` checks the HTTP status.
- Other keys are treated as response method names and compared with the
  configured value or array of values.
- If either setting is missing, `publishing` and `removing` complete
  automatically.

`eventurl_format` receives `slug`, `room`, `date`, `event`, `event_output`,
`room_output`, `year`, and `talk`.

## Schedule format and options

```perl
$schedule_format = 'yaml';
$schedule_options = {
    url => 'file:///srv/sreview/schedule.yaml',
};
```

`schedule_format` selects a parser under `SReview::Schedule`:

| Format | Name |
|---|---|
| YAML | `yaml` |
| Pentabarf XML | `penta` |
| Wafer | `wafer` |
| ICS | `ics` |
| Multiple shadow events | `multi` |
| Filter another parser | `filtered` |

`schedule_options` is passed to the parser. Most parsers use a `url`, which
can be a local file, HTTP(S) URL, or another supported source.

See [schedule formats](../schedule/index.md) for the format-specific pages.

## How the dispatcher advances talks

Each loop:

1. advances talks whose progress is `done` to the next state, regardless of
   `state_actions`;
2. claims pending talks whose state is in `state_actions`;
3. renders and runs or submits the command;
4. completes `publishing` and `removing` when the published-URL check allows;
5. sleeps ten seconds.

!!! bug "A pending talk can be claimed more than once"

    The claim update does not require `progress = 'waiting'`, and pending
    talks are not selected with `FOR UPDATE`. Two dispatchers can run the same
    state action for one talk. A waiting talk should be claimed once.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/52)

Talks stuck at progress `done` usually mean no dispatcher is running for the
event.

## Examples

### One host, no scheduler

```perl
$event = 'myconf';
$query_limit = 1;
$script_output = '/srv/sreview/script-output';
```

Run one dispatcher per worker core.

### Grid Engine

```perl
$query_limit = 0;
$state_actions = {
    cutting => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q sreview-cut <%== $talkid %>',
    # ...
};
```

See [Grid Engine](../deployment/gridengine.md).

### Repair dispatcher

```perl
$dispatch_ignore_flags = ['repair'];
```

Normal dispatcher. A second configuration with
`$dispatch_require_flags = ['repair']` handles only flagged talks.

## Common failures

- **No jobs start.** The state is absent from `state_actions`, the event name
  is wrong, or progress is not `waiting`.
- **A state action never runs after the previous state finishes.** Progress is
  not `done`, or the dispatcher is not running for the event.
- **A talk repeats the same work.** More than one dispatcher claims the same
  event, or the scheduler retried a job.
- **`publishing` or `removing` waits forever.** The URL or
  `published_headers` do not match.
- **A configuration change removed other states.** `state_actions` replaces
  the whole map; re-add the entries you need.
- **Schedule import fails.** `schedule_format` and `schedule_options` do not
  match the parser or source.

## See also

- [`sreview-dispatch`](../cli/sreview-dispatch.md)
- [`sreview-import`](../cli/sreview-import.md)
- [Schedule formats](../schedule/index.md)
- [Systemd services and cron](../deployment/systemd.md)
- [Grid Engine](../deployment/gridengine.md)
- [Configuration options](all-options.md)
