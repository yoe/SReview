# Developer manual

**Audience:** developers and integrators. For installation, deployment, and
operations, start with the [Reference](../reference/index.md) and
[How-to guides](../how-to/index.md).

This manual explains how SReview is put together and how to change it. It
covers the architecture, the talk object, review data, the REST and internal
APIs, database migrations, testing, and extension recipes.

## Start here

| Goal | Start with |
|---|---|
| Understand the runtime components and call flows | [Architecture and module map](architecture.md) |
| Load, inspect, or change a talk | [The talk object and path model](lifecycle/talk-object.md) |
| Work with corrections, flags, or the active stream | [Corrections, flags, and active stream](lifecycle/corrections-and-flags.md) |
| Add or change a web page or route | [Web application internals](web-application.md) |
| Add a new behaviour | [Extension recipes](extension-recipes.md) |
| Run the test suite | [Testing](testing.md) |

## API and data references

- [REST API reference](rest-api.md) — generated list of the documented API
  operations.
- [REST API usage](rest-api-usage.md) — authentication, common read/create
  workflows, and examples.
- [Internal API overview](internal-api/index.md) — the main Perl modules and
  their call paths.
- [Configuration API](internal-api/config/index.md) — loading, defining, and
  inspecting configuration.
- [Talk API](internal-api/talk/index.md) — generated method reference for
  `SReview::Talk`.
- [Files API](internal-api/files/index.md) — collections, file access, and
  storage backends.
- [Database migrations](database-migrations.md) — adding and testing schema,
  view, and function migrations.
- [Extension recipes](extension-recipes.md) — worked examples, starting with
  a state action that uses the Files API.

## Status

Additional chapters on the web application and generated internal API pages
are still being written. Until then, the [legacy internal API
notes](../internal-api.md) and [components overview](../components.md) remain
useful starting points.
