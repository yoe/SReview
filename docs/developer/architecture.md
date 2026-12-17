# Architecture and module map

**Audience:** developers who need to change SReview or understand how its
processes fit together.

SReview is a database-centred pipeline. The web interface, importer,
detector, dispatcher, and media scripts do not call each other directly.
They coordinate through PostgreSQL rows and the file collections. This page
maps those paths to the code. For the user-facing component overview, see
[Architecture and data model](../reference/concepts/architecture.md).

## Runtime components

| Component | Entry point | Responsibility |
|---|---|---|
| Web application | `web/sreview-web`, `lib/SReview/Web.pm` | Serves the overview, review and administration pages, the REST API, and released metadata. Reads and writes the database and serves the intermediate collection. |
| API | `lib/SReview/API.pm`, `lib/SReview/Web/Controller/*` | Defines the OpenAPI specification and dispatches API requests to controllers. |
| Dispatcher | `scripts/sreview-dispatch`, `lib/SReview/Dispatch.pm` | Finds waiting talks, claims them, and runs the command configured for their state. |
| Schedule importer | `scripts/sreview-import`, `lib/SReview/Schedule/*` | Reads a schedule through a parser and creates or updates events, rooms, tracks, speakers, and talks. |
| Detector | `scripts/sreview-detect`, `lib/SReview/Files/Factory.pm` | Scans the input collection, probes recordings, and records `raw_files` rows. |
| State scripts | `scripts/sreview-cut`, `sreview-previews`, `sreview-transcode`, `sreview-upload`, `sreview-notify`, and related commands | Perform the work for a state and update the talk's progress. |
| Database layer | `lib/SReview/Db.pm` | Creates and migrates the schema with Mojo::Pg migrations. |

The active process model is deliberately simple: a state script does not
start the next script. It updates progress, and the dispatcher advances the
talk on a later loop.

## Database coordination

The `talks` row is the centre of the workflow. It holds the event, room,
track, title, schedule times, slug, nonce, state, progress, flags, active
stream, corrections serial, and output paths. Other tables carry the
supporting data:

| Table or view | Role |
|---|---|
| `events`, `rooms`, `tracks`, `speakers` | Schedule metadata. |
| `raw_files` | One row per detected recording, with its room, stream, collection, and start and end time. |
| `corrections` | Current correction value for each talk/property pair, including the review serial. |
| `commentlog` | Reviewer and administrator comments. |
| `talk_list` | Read model used by the web application and several scripts. |
| `raw_talks` | Pairs talks with overlapping raw files and computes coverage. |

State and progress are separate:

- **State** is the pipeline position, such as `waiting_for_files`, `preview`,
  `transcoding`, or `done`.
- **Progress** is the status of the current step: `waiting`, `scheduled`,
  `running`, `done`, or `failed`.

The dispatcher only selects talks whose progress is `waiting` and whose state
has an entry in `state_actions`. The state action updates progress; the next
dispatcher loop advances the state when progress is `done`. For the full
state list and ordering, see the [state machine](../reference/state-machine.md).
For the correction, flag, and active-stream data that changes paths and
media selection, see
[corrections, flags, and active stream](lifecycle/corrections-and-flags.md).

Active job progress lives in the `talks` row. `perc`, `current_step`, and
`total_steps` are the counters used by long-running commands; currently
`sreview-transcode` is the only command that updates them while it runs.

## Module map

The per-module reference is in the
[internal API overview](internal-api/index.md). This table groups the main
modules by subsystem and shows where their responsibilities meet.

| Subsystem | Modules | Responsibility |
|---|---|---|
| Talk model | `SReview::Talk`, `SReview::Talk::State`, `SReview::Talk::Progress` | The database row and its lazy properties, corrections, flags, speakers, output names, metadata, state, and progress. |
| Configuration | `SReview::Config`, `SReview::Config::Common` | Configuration file loading, environment overrides, defaults, computed database and S3 settings, and option definitions. |
| Database | `SReview::Db` | Mojo::Pg migrations and the schema. |
| Files | `SReview::Files::Factory`, `SReview::Files::Collection::*`, `SReview::Files::Access::*` | Collection selection, listing, file creation and deletion, and per-file read, write, upload, and download. |
| Dispatch | `SReview::Dispatch` | Selects pending talks for a dispatcher instance. |
| Schedule | `SReview::Schedule::Base` and subclasses | Schedule parsing and the import object model. |
| Rendering | `SReview::Template`, `SReview::Template::SVG`, `SReview::Template::Synfig`, `SReview::Credits` | Mojo::Template rendering, credit templates, and credit preview generation. |
| Web and API | `SReview::Web`, `SReview::Web::Controller::*`, `SReview::API`, `SReview::API::Helpers`, `SReview::Access` | Mojolicious routes and helpers, web and API request handling, authentication and room-scope checks, and the OpenAPI specification. |

The module boundaries matter. For example, media scripts use
`SReview::Files::Factory` rather than constructing paths under `pubdir` or
`outputdir`, and web controllers load talks through `SReview::Talk` rather
than issuing ad hoc queries for each property. See
[the talk object and path model](lifecycle/talk-object.md) for the object's
lazy loading and path handling.

## Call flows

### Schedule import

```text
schedule file or URL
  -> SReview::Schedule::<format>
  -> sreview-import
  -> events, rooms, tracks, speakers, talks
```

`sreview-import` selects the parser named by `schedule_format`, loads the
parser's objects, and synchronizes them into the database. Stable upstream
IDs make a re-import an update rather than a new row. A talk that disappears
from the schedule is marked `ignored` while it is still in or before
`waiting_for_files`; importing it again restores it. For a complete parser
example, see [add a schedule parser](extension-recipes.md#add-a-schedule-parser).

### Detection

```text
input collection
  -> sreview-detect
  -> Media::Convert::Asset
  -> raw_files
  -> talks.progress
```

`sreview-detect` gets the input collection from `SReview::Files::Factory`,
probes each matching file, matches its room and time to scheduled talks, and
writes `raw_files` rows. It then sets progress according to whether the
recording covers the talk.

### Dispatch and state actions

```mermaid
sequenceDiagram
    participant D as sreview-dispatch
    participant DB as PostgreSQL
    participant A as state action

    D->>DB: select waiting talks in configured states
    DB-->>D: talk rows
    D->>DB: progress = scheduled
    D->>A: run rendered state_actions[state]
    A->>DB: progress = done or failed
    D->>DB: next loop: state = state_next(state) for done talks
```

`SReview::Dispatch::pending_talks` applies the state, progress, event,
flag, and query-limit filters. `sreview-dispatch` then renders the configured
command and runs it. With an external scheduler, the command submits a job;
the dispatcher only sees the submission command's status, not the job's exit
status. The action must therefore update progress itself.

### Media pipeline

```text
input collection
  -> sreview-cut
  -> intermediate collection
  -> sreview-previews
  -> review page
  -> sreview-transcode
  -> output collection
  -> sreview-upload / publishing
```

`sreview-cut` reads the input collection, applies corrections and audio
handling, and writes fragments and credit previews to the intermediate
collection. `sreview-previews` reads the intermediate fragments and writes
browser-playable review videos. `sreview-transcode` reads the approved
intermediate material, renders credits and metadata, and writes output
profiles. `sreview-upload` runs the configured upload, sync, or remove
actions against the output collection.

### Web request

```text
HTTP request
  -> SReview::Web route
  -> SReview::Web::Controller::*
  -> SReview::Talk / SReview::Files
  -> template or JSON response
```

The web application does not run media jobs. It reads and writes workflow
state and serves or links preview files. The route groups and their
authentication rules are listed in
[Web routes](../reference/web-ui/routes.md). For startup, helpers,
controllers, templates, and the login/API-key flow, see
[web application internals](web-application.md).

## Configuration and collections

Configuration is loaded by `SReview::Config::Common::setup`. The configuration
file is `config.pm` under `SREVIEW_WDIR` when that variable is set; otherwise
SReview uses `./config.pm` when present, then `/etc/sreview/config.pm`, and
finally the built-in defaults. Environment variables named `SREVIEW_*` and
computed settings such as `dbistring` and the S3 access configuration are
applied on top. See
[Configuration sources and precedence](../reference/configuration/index.md)
and the [Configuration API](internal-api/config/index.md).

Collections are selected by `accessmethods`. `SReview::Files::Factory`
loads the class named by the collection's entry and constructs it from the
collection base value. The resulting `Collection` object lists files and
creates or deletes them; its `Access` objects read, write, upload, download,
and delete one file. The relative name inside the collection is the stable
contract between hosts and backends.

Do not open collection paths directly. Use the factory and the returned
objects, including the `filename` property when a local tool needs a path.
The [state action recipe](extension-recipes.md#use-the-files-api-never-direct-paths)
shows the pattern in a script.

## Concurrency and idempotency

The dispatcher is built around one state action per waiting talk. It marks a
selected talk's progress as `scheduled` before running the action. The action
must make its work idempotent because a failed or interrupted run can be
retried.

With a DRM, the action command usually submits a job. The dispatcher does not
see that job's exit status, and the job must update progress when it finishes
through the same database. A job that dies without updating progress leaves
the talk in `scheduled` or `running` until an administrator repairs it.

Use one dispatcher per state when testing. For multiple dispatchers, see
[Configure multiple dispatchers without a DRM](../how-to/multiple-dispatchers.md).

## Extension points

The [internal API overview](internal-api/index.md) lists the starting point
for new configuration options, schedule formats, file backends, API
operations, credit behaviour, and schema changes. For a worked example of
adding behaviour without changing the core pipeline, see
[Add a state action](extension-recipes.md).

## Verification

Architecture changes are usually cross-cutting. Run the complete Perl test
suite and the documentation checks:

```bash
prove -l
prove -l docs/tests/140-pod-syntax.t docs/tests/141-state-docs.t \
  docs/tests/142-api-docs.t
make -C docs build MKDOCS=mkdocs
```

The diagrams are Mermaid text, so they can be reviewed in the source and
validated with:

```bash
node docs/tools/check-mermaid.js
```

## See also

- [Architecture and data model](../reference/concepts/architecture.md)
- [State machine](../reference/state-machine.md)
- [Database schema](../reference/database/schema.md)
- [Files and collections](../reference/files/index.md)
- [Web routes](../reference/web-ui/routes.md)
- [Internal API overview](internal-api/index.md)
- [Extension recipes](extension-recipes.md)
- [Testing](testing.md)
