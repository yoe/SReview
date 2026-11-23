# Database migrations

**Audience:** developers who change SReview's database schema, views, or
stored procedures.

SReview stores its database definition as Mojo::Pg migrations in
`lib/SReview/Db.pm`. The same file creates a new database and upgrades an
existing one. This page explains how to add a migration.

For the administrator procedure that applies migrations during an upgrade,
see [Upgrades and database migrations](../reference/operations/upgrades.md).

## How the migration streams work

`SReview::Db` declares two migration sets in the `__DATA__` section of
`lib/SReview/Db.pm`:

| Stream | Section | Contents |
|---|---|---|
| `init` | `@@ init` | Tables, columns, constraints, indexes, types, enums, seed rows, and some views and functions |
| `code` | `@@ code` | Views, functions, and other objects that are safer to recreate around schema changes |

`SReview::Db::init` applies them in this order:

1. migrate `code` down to version 0;
2. migrate `init` up to its latest version;
3. migrate `code` up to its latest version.

Rolling `code` back first removes views and functions that depend on tables
and types. The `init` migration can then change the schema, and the `code`
migrations recreate their objects against the new schema.

Both streams also apply to an existing database. `init` is not limited to
first-time setup; it is the stream for all schema migrations. The
`mojo_migrations` table records the active version of each stream:

```sql
SELECT name, version FROM mojo_migrations ORDER BY name;
```

Mojo::Pg runs each migration inside a transaction. A migration is therefore
applied as a whole or not at all: if one statement fails, every change in
that migration is rolled back and the recorded version does not advance.
This also means that every statement must work inside a transaction. Some
schema changes are difficult for that reason; adding a value to an enum is
the main example, described in [Change an enum](#change-an-enum).

Because `code` is migrated down before `init`, a failed `init` migration
leaves `code` at version 0. Fix the migration and run the migration command
again; the next run recreates the `code` objects.

## Find the next version

Use one greater than the highest existing version in the stream you change.
At the time of writing, `init` ends at version 34 and `code` ends at version
9. Do not reuse or edit a version that has already been applied.

## Add a schema migration

Schema changes go in `@@ init`. Append a new version with an `up` block and
a matching `down` block. For example, to add a table for review notes:

```sql
-- 35 up
CREATE TABLE review_notes (
    id SERIAL PRIMARY KEY,
    talk integer REFERENCES talks(id) ON DELETE CASCADE,
    note text NOT NULL,
    created timestamptz NOT NULL DEFAULT now()
);
-- 35 down
DROP TABLE review_notes;
```

Keep the `down` block correct; it is part of the migration set and is
exercised by the test suite.

Apply the migration with the same command administrators use:

```bash
sreview-config --action=initdb
```

The web service also applies pending migrations at startup.

## Add a view or function

Views, functions, and triggers go in `@@ code`. For example, to add a view
that counts the notes from the table above:

```sql
-- 10 up
CREATE VIEW review_note_counts AS
 SELECT talk, count(*) AS notes
 FROM review_notes
 GROUP BY talk;
-- 10 down
DROP VIEW review_note_counts;
```

The startup order means the view can safely reference a table added in the
same release:

1. `code` is migrated down, so `review_note_counts` is dropped;
2. `init` creates `review_notes`;
3. `code` is migrated up, so `review_note_counts` is created.

Schema changes belong in `@@ init`, not `@@ code`. `SReview::Db::init` rolls
`code` back to version 0 before it applies `init`, so a table or column
created only in `code` would be dropped before the schema upgrade and would
not exist afterwards. Put the table or column in `init`; put views and
functions that depend on it in `code`.

## Change an enum

PostgreSQL does not allow a newly added enum value to be used until the
transaction that added it commits. Mojo::Pg runs a migration as one
transaction and cannot commit halfway through, so a migration that adds a
value with `ALTER TYPE ... ADD VALUE` and then uses it, for example as a
default or in an `UPDATE`, fails.

The workaround is to replace the enum type with a new type that contains the
value. PostgreSQL creates the new type, casts the column, and drops the old
type in the same transaction.

For example, suppose a new `cancelled` progress value is being added to the
`jobstate` enum:

```sql
-- 34 up
CREATE TYPE jobstate_new AS ENUM (
    'waiting',
    'scheduled',
    'running',
    'done',
    'failed',
    'cancelled'
);
ALTER TABLE talks ALTER COLUMN progress DROP DEFAULT;
ALTER TABLE talks ALTER COLUMN progress TYPE jobstate_new
    USING (progress::text)::jobstate_new;
ALTER TABLE talks ALTER COLUMN progress SET DEFAULT 'waiting';
DROP TYPE jobstate;
ALTER TYPE jobstate_new RENAME TO jobstate;

-- 34 down
UPDATE talks SET progress = 'failed' WHERE progress = 'cancelled';
CREATE TYPE jobstate_old AS ENUM (
    'waiting',
    'scheduled',
    'running',
    'done',
    'failed'
);
ALTER TABLE talks ALTER COLUMN progress DROP DEFAULT;
ALTER TABLE talks ALTER COLUMN progress TYPE jobstate_old
    USING (progress::text)::jobstate_old;
ALTER TABLE talks ALTER COLUMN progress SET DEFAULT 'waiting';
DROP TYPE jobstate;
ALTER TYPE jobstate_old RENAME TO jobstate;
```

The `down` block maps rows that use the removed value to a value that remains
before it changes the type. Do the same for any other enum whose values are
not safe to drop.

The same pattern applies to `talkstate`, but its type definition lists every
existing state in order. If an object created in `@@ init` depends on the
enum, drop it in the same migration and recreate it after the rename. Objects
from `@@ code` are already gone because `code` was migrated down first.

Update the Perl definition and the documentation to match the database order:

- `lib/SReview/Talk/Progress.pm` for `jobstate`;
- `lib/SReview/Talk/State.pm`, `docs/reference/state-machine.md`, and
  `docs/reference/database/schema.md` for `talkstate`.

## Test the migration

`t/040-db.t` initializes the database, rolls it back with
`SReview::Db::selfdestruct`, and initializes it again. That exercises the
`up` and `down` paths of every migration. Run it against a disposable
database:

```bash
createdb sreview-test
SREVIEWTEST_DB=sreview-test prove -lv t/040-db.t
```

The test clobbers and recreates the database.

If the migration changes states, API schemas, or the database reference,
regenerate and test the documentation as well:

```bash
make -C docs generate
prove -l docs/tests/140-pod-syntax.t docs/tests/141-state-docs.t \
  docs/tests/142-api-docs.t
```

## Update the documentation

A schema or enum change usually requires updates outside `lib/SReview/Db.pm`:

- `docs/reference/database/schema.md` for tables, columns, views, and
  functions;
- `docs/reference/state-machine.md` for talk or job state changes;
- `docs/reference/database/index.md` for common queries that use the changed
  objects;
- generated state, configuration, CLI, or API pages when their source
  changes.

Keep the reference page factual and link to the migration as the source of
truth. Do not edit generated pages by hand.

## Roll back

The `down` blocks are part of the migration set and are exercised by
`t/040-db.t`. `SReview::Db::selfdestruct` is the module entry point used by
the test suite to migrate the streams back.

To return a database to an earlier schema version, stop the services, take a
backup, and run the down migrations to the target versions with your
deployment's migration procedure. If you are returning to an earlier SReview
release, reinstall the matching packages or source, restore the configuration,
and start the services. See
[Upgrades and database migrations](../reference/operations/upgrades.md#rolling-back).

## See also

- [Upgrades and database migrations](../reference/operations/upgrades.md)
- [Database schema](../reference/database/schema.md)
- [Database access and common queries](../reference/database/index.md)
- [Extension recipes](extension-recipes.md)
- [Testing](testing.md)
- [State machine](../reference/state-machine.md)
- [`lib/SReview/Db.pm`](https://salsa.debian.org/debconf-video-team/sreview/blob/main/lib/SReview/Db.pm)

## Test notes

`t/040-db.t` exercises the migration streams, including initialization,
rollback, and reinitialization. Tested on Debian 13 with PostgreSQL 17.12 and
SReview 0.12.0 from the source tree.
