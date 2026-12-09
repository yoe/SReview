# Database access and common queries

**Audience:** administrators who need to inspect or repair SReview data with
SQL.

SReview stores all workflow state in PostgreSQL. The schema is defined by the
migrations in `SReview::Db`; the table and view purposes are summarised in
[architecture and data model](../concepts/architecture.md#3-the-database-model).

## Connecting

Use the same database named in `dbistring`:

```bash
psql -d sreview
```

For a remote database:

```bash
psql -h db.example.org -U sreview -d sreview
```

The application may use a local socket even when `psql` needs a host. Check
`dbistring` with:

```bash
sreview-config --get=dbistring
```

Use `\dt` for tables, `\dv` for views, and `\d+ <table>` for columns and
constraints.

## Enumerations

Talk states and job progress are PostgreSQL enums:

```sql
SELECT unnest(enum_range(NULL::talkstate)) AS state;
SELECT unnest(enum_range(NULL::jobstate)) AS progress;
```

The enum order matters: state comparisons such as “before preview” rely on
it.

## Finding a talk

By nonce:

```sql
SELECT id, title, state, progress
FROM talks
WHERE nonce = '<nonce>';
```

By slug within an event:

```sql
SELECT talks.id, talks.title, talks.state, talks.progress
FROM talks
JOIN events ON events.id = talks.event
WHERE events.name = 'testevent'
  AND talks.slug = 'quickstart-talk';
```

The `talk_list` view adds the event, room, speaker list, and output fields:

```sql
SELECT *
FROM talk_list
WHERE id = <talkid>;
```

## State, progress, and assignments

```sql
SELECT id, title, state, progress, reviewer, flags
FROM talks
WHERE id = <talkid>;
```

`reviewer` is a user ID. Resolve it with:

```sql
SELECT talks.id, talks.title, users.email, users.name
FROM talks
LEFT JOIN users ON users.id = talks.reviewer
WHERE talks.id = <talkid>;
```

Flags are JSONB, for example `{"can_inject": true, "is_injected": true}`.

## Corrections

Correction values are stored per talk and property:

```sql
SELECT properties.name, corrections.property_value
FROM corrections
JOIN properties ON properties.id = corrections.property
WHERE corrections.talk = <talkid>
ORDER BY properties.name;
```

The serial in `properties.name = 'serial'` counts completed review rounds.
Offsets are cumulative.

## Comments

```sql
SELECT logdate, state, comment
FROM commentlog
WHERE talk = <talkid>
ORDER BY logdate;
```

`commentlog` is the source of truth for comments. The `talks.comments`
column is a legacy alternate field used only by legacy pages, not by the
current review workflow.

## Raw-file coverage

```sql
SELECT *
FROM raw_talks
WHERE talkid = <talkid>;
```

`raw_talks` pairs the talk with overlapping raw files and computes overlap,
coverage, and starting offset. It is the read model used by detection and
correction logic.

List raw files for a room:

```sql
SELECT id, filename, starttime, endtime, stream, collection_name
FROM raw_files
WHERE room = <roomid>
ORDER BY starttime;
```

## Notifications and recipients

```sql
SELECT *
FROM mailers
WHERE nonce = '<nonce>';
```

The view contains speaker email addresses and the talk nonce. Track managers
are resolved separately by the notification code.

## Users

```sql
SELECT id, email, name, isadmin, isvolunteer, room
FROM users
ORDER BY id;
```

Passwords are stored as `crypt()` hashes. Do not edit them directly; use the
user-management routes or `sreview-user`.

## Events, rooms, and tracks

```sql
SELECT * FROM events ORDER BY name;
SELECT * FROM rooms ORDER BY name;
SELECT * FROM tracks ORDER BY name;
```

Rooms use `name` for display, `altname` for detection, and `outputname` for
output paths when configured.

## Schema and migrations

```sql
SELECT name, version
FROM mojo_migrations
ORDER BY name, version;
```

The `init` migration set contains the schema and later table changes; `code`
contains stored procedures. See
[upgrades and migrations](../operations/upgrades.md).

## Database size

```sql
SELECT pg_size_pretty(pg_database_size(current_database()));
```

Largest tables:

```sql
SELECT relname, pg_size_pretty(pg_total_relation_size(oid)) AS size
FROM pg_class
WHERE relkind = 'r' AND relnamespace = 'public'::regnamespace
ORDER BY pg_total_relation_size(oid) DESC
LIMIT 10;
```

## Changing data directly

Prefer the web interface, `sreview-config`, `sreview-user`, and the API.

If direct SQL is necessary:

- wrap related changes in a transaction;
- change `state` and `progress` together only when you understand the state
  machine;
- keep a backup before bulk changes;
- remember that `progress = 'done'` causes the dispatcher to advance the
  talk automatically.

Common legitimate uses are inspecting data, correcting a single stuck row,
and recovering from a failed job.

## Common failures

- **`psql` connects to the wrong database.** Check `dbistring` and the host.
- **A query returns no talk.** The nonce or slug may belong to another event.
- **Enum comparisons behave unexpectedly.** Check the enum order and the
  current `state`.
- **Corrections look duplicated.** The table holds one row per talk/property;
  use the property name, not the numeric ID in ad-hoc queries.
- **A direct state change is undone.** The dispatcher advanced a talk whose
  progress was `done`.
- **A flag is ignored.** Confirm the JSONB value is a boolean and the flag
  name matches `dispatch_require_flags`/`dispatch_ignore_flags`.

## See also

- [Database schema](schema.md)
- [Architecture and data model](../concepts/architecture.md)
- [State machine](../state-machine.md)
- [Monitoring and health checks](../operations/monitoring.md)
- [Upgrades and migrations](../operations/upgrades.md)
- [Backup and restore](../operations/backup-restore.md)
