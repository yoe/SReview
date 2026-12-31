# Testing

**Audience:** developers and integrators who change SReview or add tests.

SReview has Perl tests under `t/`, JavaScript tests under `t/js/`, and
documentation checks in the docs build.

## Prerequisites

Install the build and test dependencies, for example with:

```bash
cpanm --installdeps .
```

You also need:

- `ffmpeg` and `ffprobe`;
- `inkscape` for credit-template tests;
- a PostgreSQL database you may destroy for database tests;
- `Media::Convert` with the features used by the tests;
- Node.js and the packages listed in `.gitlab-ci.yml` for JavaScript tests.

## Test layout

| Area | Tests |
|---|---|
| Configuration | `t/010-config.t`, `t/011-config-common.t` |
| Talk types and states | `t/012-talk-enums.t`, `t/090-talk.t`, `t/091-fragments.t` |
| Database | `t/040-db.t` |
| Files and collections | `t/013-files-collection-base.t`, `t/095-files.t` |
| Dispatch | `t/056-dispatch-flags.t` |
| Scheduling | `t/085-schedule-export.t`, `t/130-schedule.t` |
| Media pipeline | `t/080-runthrough.t`, `t/086-cut-with-gaps.t`, `t/095-synfig.t` |
| Mojolicious and API | `t/100-mojo.t`, `t/101-volunteer.t`, `t/110-api.t`, `t/014-api-helpers.t` |
| Credits | `t/115-credit-previews.t` |
| Data types | `t/120-types.t` |
| Documentation | `docs/tests/140-pod-syntax.t`, `docs/tests/141-state-docs.t`, `docs/tests/142-api-docs.t`, `docs/tests/143-files-api-docs.t`, `docs/tests/144-talk-api-docs.t`, `docs/tests/145-talk-enum-docs.t`, `docs/tests/146-config-api-docs.t`, `docs/tests/147-schedule-api-docs.t`, `docs/tests/149-remaining-api-docs.t`, `docs/tests/150-web-controller-docs.t` |
| JavaScript | `t/js/*.test.js` |

Fixtures live in `t/testvids/` and `t/test.cf`.

## Running the Perl tests

Run everything:

```bash
prove -l
```

Run one file:

```bash
prove -lv t/040-db.t
```

Tests that need a database check `SREVIEWTEST_DB` and skip when it is unset:

```bash
SREVIEWTEST_DB='sreview-test;host=localhost;user=sreview' prove -lv t/040-db.t
```

Use a disposable database. Database tests may clobber and recreate it.

For S3 coverage, set:

```bash
SREVIEWTEST_S3_CONFIG='{"default":{"aws_access_key_id":"...","aws_secret_access_key":"...","secure":0,"host":"localhost:8333"}}'
SREVIEWTEST_BUCKET=test
```

The CI setup script configures the local S3-compatible endpoint.

## Full pipeline test

`t/080-runthrough.t` exercises detection, cutting, previews, review, and
transcoding. It requires the database and media tools and is the best check
for a change that crosses components.

```bash
SREVIEWTEST_DB='sreview-test;host=localhost;user=sreview' prove -lv t/080-runthrough.t
```

The test creates working files under `t/` and a `config.pm`; run it in a
scratch checkout or clean up afterwards.

## Documentation tests

Documentation tests are kept out of `t/` so the normal Perl test suite does not
depend on generated documentation. Run them separately:

```bash
prove -l docs/tests/140-pod-syntax.t docs/tests/141-state-docs.t \
  docs/tests/142-api-docs.t docs/tests/143-files-api-docs.t \
  docs/tests/144-talk-api-docs.t docs/tests/145-talk-enum-docs.t \
  docs/tests/146-config-api-docs.t docs/tests/147-schedule-api-docs.t \
  docs/tests/149-remaining-api-docs.t docs/tests/150-web-controller-docs.t
```

`docs/tests/142-api-docs.t` reads the generated
`docs/developer/rest-api.md`, `docs/tests/143-files-api-docs.t` reads the
generated Files API pages, `docs/tests/144-talk-api-docs.t` reads the
generated Talk API page, `docs/tests/145-talk-enum-docs.t` reads the
generated state and progress enum pages,
`docs/tests/146-config-api-docs.t` reads the generated Configuration API
pages, `docs/tests/147-schedule-api-docs.t` reads the generated Schedule API
pages, `docs/tests/149-remaining-api-docs.t` reads the remaining core module
pages, and `docs/tests/150-web-controller-docs.t` reads the generated web
controller pages. Generate the documentation first:

```bash
make -C docs generate
```

The CI `docs:build` job runs the generators before these tests and before the
strict MkDocs build.

## JavaScript tests

```bash
nyc --hook-run-in-context --hook-run-in-this-context --all \
  --include='web/public/*.js' --reporter=text \
  node --test t/js/*.test.js
```

The CI `js:test` job installs Node, jsdom, jQuery, and `node-nyc`, and emits
JUnit and Cobertura reports.

## Mermaid check

```bash
node docs/tools/check-mermaid.js
```

The CI `docs:mermaid` job runs the same check with Mermaid CLI.

## CI coverage

The main `.build` job runs `prove` under Devel::Cover with PostgreSQL and
SeaweedFS services, then produces Cobertura coverage. A change that only
passes locally should still be checked against that job's service setup.

## Writing tests

- Use `Test::More` and `done_testing` or a fixed plan.
- Skip database tests when `SREVIEWTEST_DB` is unset.
- Use `File::Temp` or the existing `t/` fixtures; clean up created files.
- Write script-running tests for both supported modes: a development checkout
  using `scripts/sreview-*` with the correct `-I` path, and an installed
  system using `/usr/bin/sreview-*` after `make install`. Detect the mode the
  same way `t/080-runthrough.t` does with its `$scriptpath` logic; do not
  hard-code one location.
- For a bug fix, add a test that fails before the fix and passes after it.

## Common failures

- **Database tests skip.** `SREVIEWTEST_DB` is unset.
- **Database connection fails.** Check the test DSN, PostgreSQL service, and
  permissions.
- **The full pipeline test fails early.** Check `ffmpeg`, `inkscape`, and
  `Media::Convert`, then inspect the test's script output.
- **`docs/tests/142-api-docs.t` cannot open the REST page.** Run
  `make -C docs generate`.
- **JavaScript tests cannot find modules.** Install `node-jsdom`,
  `node-jquery`, and `node-nyc`.
- **Coverage or JUnit output is missing.** Check the CI variables and the
  reporter paths in `.gitlab-ci.yml`.

## See also

- [Developer manual](index.md)
- [REST API](rest-api.md)
- [Architecture and data model](../reference/concepts/architecture.md)
- [State machine](../reference/state-machine.md)
- [CI configuration](https://salsa.debian.org/debconf-video-team/sreview/-/blob/main/.gitlab-ci.yml)
