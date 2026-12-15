# Developer manual

**Audience:** developers and integrators. System administrators will also use the build and release material.

This section will document SReview's architecture, REST API, internal Perl APIs, database migrations, web application, testing, and extension points.

The [architecture and module map](architecture.md) describes the runtime components and call flows. The [talk object and path model](lifecycle/talk-object.md) explains the central `SReview::Talk` object and its intermediate and output paths. The [corrections and flags](lifecycle/corrections-and-flags.md) page explains the review data that changes talk paths and media processing. The generated [REST API reference](rest-api.md) lists all documented API operations. The [database migration guide](database-migrations.md) explains how to add and test schema, view, and function migrations. The [internal API overview](internal-api/index.md) maps the main Perl modules and call paths. The [testing guide](testing.md) covers the Perl, JavaScript, documentation, and CI test suites. The [extension recipes](extension-recipes.md) show how to add new behaviour, starting with a state action that uses the Files API.

The rest of the developer manual is being written in later phases. Until then, the existing [legacy internal API notes](../internal-api.md) and [components overview](../components.md) are additional starting points.
