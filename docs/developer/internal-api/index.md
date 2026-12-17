# Internal API overview

**Audience:** developers and integrators who need to change SReview or call
its Perl modules.

SReview's internal APIs are documented in POD in the source tree. This page
maps the main modules and the paths between them.

Read a module's POD with:

```bash
perldoc -Ilib SReview::Talk
perldoc -Ilib SReview::Files::Factory
```

## Module map

| Module | Responsibility |
|---|---|
| `SReview::Talk` | The central talk object: database row, state and progress, corrections, flags, paths, metadata, speakers, and output names. |
| `SReview::Talk::State` | The `talkstate` enum and ordering/transition helpers. |
| `SReview::Talk::Progress` | The `jobstate` enum. |
| `SReview::Config` | Configuration file discovery, loading, environment overrides, dump, and update. |
| `SReview::Config::Common` | Defines SReview's configuration options and their defaults. |
| `SReview::Db` | Database migrations, schema access, and helpers. |
| `SReview::Files` | Collection and file-access abstraction. |
| `SReview::Files::Factory` | Creates a collection from `accessmethods`. |
| `SReview::Files::Collection::*` | Listing and collection operations for `direct`, `S3`, `SFTP`, and HTTP. |
| `SReview::Files::Access::*` | Accessing one file: download, upload, delete, metadata. |
| `SReview::Template` | Mojo::Template wrapper with the talk object and legacy replacements. |
| `SReview::Template::SVG` / `Synfig` | Credit-template rendering. |
| `SReview::Credits` | Credit rendering, previews, and template selection. |
| `SReview::Web` | Mojolicious application, routes, helpers, sessions, and CSP. |
| `SReview::Web::Controller::*` | Web and API request handlers. |
| `SReview::API` | Embedded OpenAPI specification and API helpers. |
| `SReview::Schedule::Base` and subclasses | Schedule parsing and import. |

Small helpers used by individual scripts, such as `SReview::Dispatch` and
`SReview::CodecMap`, are intentionally omitted from this conceptual map. Their
POD is the reference for their behaviour.

## Typical call paths

### CLI media command

```text
script
  -> SReview::Config::Common::setup
  -> DBI / SReview::Db
  -> SReview::Talk->new
  -> SReview::Files::Factory->create
  -> Media::Convert::Asset / Pipe
```

The script reads configuration, connects to the database, loads the talk,
resolves collections, runs the media command, and updates state/progress
through the talk object or SQL.

### Web request

```text
SReview::Web route
  -> SReview::Web::Controller::*
  -> SReview::Talk / SReview::Files
  -> template render or JSON response
```

The web application does not run media jobs. It reads and writes workflow
state and serves or links preview files.

### Schedule import

```text
sreview-import
  -> SReview::Config
  -> SReview::Schedule::Base subclass
  -> database updates
```

## Configuration options

Options are defined in `SReview::Config::Common`. Adding one requires:

1. a `define` call with a description and default;
2. use of the option in the relevant code;
3. regenerated `configuration/all-options.md`;
4. tests for the behaviour.

See the [Configuration API](config/index.md),
[`SReview::Config`](config/config.md), and
[`SReview::Config::Common`](config/common.md) pages for the loading and
definition API.

The generated option list is produced by
`docs/tools/gen-config-reference.pl`; do not edit it by hand.

## Talks and states

`SReview::Talk` wraps the `talks` row and related data. State and progress are
enums; their order is significant for comparisons such as “before preview”.

The full module reference is on the [Talk API](talk/index.md) page. The
[state enum](talk/state.md) and [progress enum](talk/progress.md) pages
document the ordering rules used by the pipeline. The narrative
[talk object and path model](../lifecycle/talk-object.md) explains loading,
lazy values, and paths.

Changes to states or transitions affect the dispatcher, web controllers,
documentation tests, and existing rows. Treat them as schema changes, not as
local refactors.

## Files and collections

Use `SReview::Files::Factory` to create a collection; do not open media paths
directly. The [state action recipe](../extension-recipes.md#use-the-files-api-never-direct-paths)
shows the complete pattern in an action script.

- [Files API overview](files/index.md)
- [`SReview::Files::Factory`](files/factory.md)
- [`SReview::Files::Collection::Base`](files/collection.md)
- [`SReview::Files::Access::Base`](files/access.md)

Collection methods list children and create/delete files. Access methods read,
write, and delete a single file. `direct` works on local or shared
filesystems; `S3`, `SFTP`, and HTTP backends implement the same relative-name
contract.

See [files and collections](../../reference/files/index.md) for the user-facing
rules.

## Templates and credits

`SReview::Template` renders Mojo::Template with `$talk` and optional variables.
SVG and Synfig processors add format-specific handling. `SReview::Credits`
selects and renders credit previews.

Template changes usually need no migration, but generated documentation and
tests may need updates.

## Web and API

`SReview::Web` defines routes, session handling, helpers, static paths, and
the Content-Security-Policy. Controllers implement the pages and API actions.

The embedded OpenAPI specification lives in `SReview::API`. The generated
REST reference and OpenAPI YAML are produced during the documentation build.
See [REST API usage](../rest-api-usage.md) for authentication and examples,
and the [web controllers](controllers/index.md) reference for controller
actions.

## Schedule parsers

Parsers subclass `SReview::Schedule::Base` and return event, room, track,
speaker, and talk objects. `sreview-import` synchronizes them into the database.
See the [Schedule API](schedule/index.md) for the base classes.

When adding a parser:

1. implement the module;
2. add its POD and generator invocation;
3. add navigation and an overview link;
4. add tests for parsing and import.

## Extension points

| Change | Main files |
|---|---|
| New configuration option | `lib/SReview/Config/Common.pm`, consumers, tests |
| New state or transition | `lib/SReview/Talk/State.pm`, dispatcher, controllers, docs tests |
| New file backend | `lib/SReview/Files/Collection/*`, `Access/*`, `accessmethods` |
| New schedule format | `lib/SReview/Schedule/*`, importer, generator/Ci |
| New API operation | `lib/SReview/API.pm`, web controller, OpenAPI docs test |
| New credit or metadata behaviour | `SReview::Template`, `Credits`, `Talk::get_metadata` |

## Core module reference

| Module | Reference |
|---|---|
| `SReview::Access` | [Access](access.md) |
| `SReview::API` | [API](api.md) |
| `SReview::API::Helpers` | [API helpers](api-helpers.md) |
| `SReview::Credits` | [Credits](credits.md) |
| `SReview::Db` | [Database](db.md) |
| `SReview::Dispatch` | [Dispatcher](dispatch.md) |
| `SReview::Web` | [Web application](web.md) |
| `SReview::Files::Base` | [Files base object](files/base.md) |

## Testing and generated documentation

- Developer tests: [testing guide](../testing.md).
- Generated CLI/config/API pages: `docs/Makefile`, `docs/tools/`.
- Schema changes: `SReview::Db` migrations and
  [upgrades](../../reference/operations/upgrades.md).

## See also

- [Developer manual](../index.md)
- [Architecture and module map](../architecture.md)
- [The talk object and path model](../lifecycle/talk-object.md)
- [Corrections, flags, and active stream](../lifecycle/corrections-and-flags.md)
- [Testing](../testing.md)
- [REST API](../rest-api.md)
- [Architecture and data model](../../reference/concepts/architecture.md)
- [Database schema](../../reference/database/schema.md)
- [Files and collections](../../reference/files/index.md)
