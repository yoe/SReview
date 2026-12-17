# Backup and restore

**Audience:** administrators who need to protect an SReview installation or
recover it after data loss.

A complete backup has four parts:

1. the PostgreSQL database;
2. the media collections;
3. configuration, templates, and schedules;
4. secrets and external publishing metadata.

Losing the database loses talks, corrections, reviews, users, and state.
Losing the output collection loses the published videos. The intermediate
collection can usually be regenerated. The input collection is the only data
that cannot be regenerated at all: it normally belongs to the recording
system, but verify that its backup exists and can actually be restored.

## What to back up

| Item | Why | Notes |
|---|---|---|
| PostgreSQL database | Talks, corrections, users, comments, progress | Dump it with `pg_dump`; do not copy a live data directory. |
| Output collection | Final videos and multipass logs | Back up after jobs finish, or snapshot the volume. |
| Input collection | Raw recordings | The only irreproducible data. Verify the recording system's backup rather than assuming it exists. |
| Intermediate collection | Cut fragments, previews, audio samples | Usually regenerable; back up only if regeneration is too expensive. |
| Extra collections | Injection or publishing targets | Back up anything that is not reproducible. |
| `/etc/sreview/config.pm` | Collection paths, profiles, templates, credentials | Contains secrets. |
| Credit, email, and metadata templates | Output appearance and notifications | Keep the files referenced by the configuration. |
| Schedule sources | Re-importing after a restore | Keep the YAML, Pentabarf XML, or Wafer source. |
| Apache/nginx, systemd, and database configuration | Rebuilding hosts | Includes TLS keys and proxy settings. |

## Database backup

Use a logical dump:

```bash
pg_dump --format=custom --file=sreview.dump sreview
```

For a cluster-wide backup including roles and tablespaces, use `pg_dumpall`
instead. Keep the PostgreSQL version compatible with the restore target.

The database uses the `pgcrypto` and `plpgsql` extensions. A restore into a
fresh database must create them before loading data, or the dump must include
the extension definitions.

Do not back up a running PostgreSQL data directory with a plain filesystem
copy. A logical dump is consistent without stopping the application. For
continuous protection, enable PostgreSQL WAL archiving or streaming
replication according to the PostgreSQL documentation.

## Media backup

A globally consistent snapshot of the database and the media is not
required. The database itself must be consistent, but the media collections
can be copied while jobs are running. If a job is interrupted, captures a
partial file, or is missed by the backup, rerun that job after the restore.

### Input collection

The input collection deserves separate attention. It is the source for every
later stage and cannot be recreated by SReview. Confirm that:

- the recording system's backup covers the whole input root;
- the backup is retained for long enough to cover the event and its review;
- a test restore produces usable files;
- checksums or object-store versioning detect corruption and deletion;
- lifecycle rules or retention policies do not remove recordings that are
  still needed.

Do not rely on the recording system's backup existing without checking it.

### Direct/NFS collections

Snapshot or copy the collections while jobs may be running. There is no need
to stop the dispatcher. If the backup contains an incomplete output file,
rerun the transcode or upload for that talk.

### S3 collections

Use bucket versioning, replication, or a separate backup bucket. Check that:

- lifecycle rules do not expire objects you still need;
- multipart uploads and incomplete objects are handled;
- the backup includes the output and any extra collections that matter.

A missed or incomplete upload can be retried.

### SFTP collections

Back up the remote directory. The same relaxed rules apply: an incomplete
file can be regenerated or recopied. Keep the credentials needed to restore
it.

## Configuration and secrets

Back up:

- `/etc/sreview/config.pm`;
- every template file referenced by it;
- schedule sources;
- TLS certificates and private keys;
- database credentials;
- S3, SFTP, and API secrets.

Configuration may contain plaintext credentials. Store the backup encrypted
and restrict access.

## Restore order

1. Install the same or a compatible SReview version and its dependencies.
2. Restore `/etc/sreview/config.pm` and template files.
3. Create an empty PostgreSQL database and the `pgcrypto` and `plpgsql`
   extensions.
4. Restore the database dump.
5. Restore the media collections at the configured locations.
6. Adjust collection paths, URLs, and access methods if the host layout
   changed.
7. Start PostgreSQL, `sreview-web`, and `sreview-dispatch`.
8. Verify the installation.

Do not run `sreview-config --action=initdb` against a database that already
contains restored data; it is for initializing an empty database.

## Restoring the database

Example with a custom-format dump:

```bash
createdb sreview
psql sreview -c 'CREATE EXTENSION IF NOT EXISTS pgcrypto; CREATE EXTENSION IF NOT EXISTS plpgsql;'
pg_restore --dbname=sreview --clean --if-exists sreview.dump
```

If the dump includes roles or ownership, restore it as a superuser or adjust
ownership afterwards. The `dbistring` in the configuration must point at the
restored database.

## Restoring media

Place the collection contents at the paths or URLs selected by
`accessmethods`. The relative names must match what the database expects:

```text
input:        main/2026-06-01/13:00:00.mp4
intermediate: <nonce path>/<serial>/main.webm
output:       testevent/main/2026-06-01/quickstart-talk.webm
```

A different absolute path is fine if the collection root is configured
correctly. A different relative name is not.

If a restored media file is missing or incomplete, rerun the stage that
produces it rather than trying to repair the backup.

## Verification

After a restore:

- run `sreview-config --action=dump` and check the important values;
- confirm talks, users, and raw files with SQL;
- open `/overview` and a review link;
- check that preview videos and audio samples load;
- check `/released` for completed talks;
- run `sreview-detect --verbose` and confirm it does not create duplicate
  raw-file records;
- run one dispatcher loop or a single media command on a test talk.

## Common failures

- **The database restores but tables or extensions are missing.** Restore
  into a fresh database and create `pgcrypto` and `plpgsql` first.
- **The application connects to the old database.** Update `dbistring`.
- **Media files are present but the application cannot find them.** Check
  collection roots, `accessmethods`, and relative names.
- **Users cannot log in after restore.** The `users` table was not restored,
  or passwords were reset.
- **Review sessions are invalid.** Set the same `secret`, or expect users to
  log in again.
- **Output videos are missing.** The output collection was not included in
  the backup, or upload actions copied files outside it.
- **A backup contains development credentials.** Replace the secret, API key,
  and administrator password after restoring a lab snapshot.
- **S3 objects disappeared.** Check lifecycle rules and versioning.
- **Restored jobs immediately run again.** Progress and state were restored
  consistently; check whether a dispatcher is running against the restored
  database.

## See also

- [Back up the database and collections](../../how-to/backup.md)
- [Storage layouts](../deployment/storage-layouts.md)
- [Systemd services and cron](../deployment/systemd.md)
- [Debian packages](../deployment/debian-packages.md)
- [State machine](../state-machine.md)
- [Configuration sources and precedence](../configuration/index.md)
