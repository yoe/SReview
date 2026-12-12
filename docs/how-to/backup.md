# Back up the database and collections

**Goal:** create a restorable backup of the SReview database, published
videos, and configuration.

**Audience:** system administrators.

## When to use this

Use this before upgrades, migrations, storage changes, or other risky work,
and on a regular schedule. A useful backup contains more than the database:
the output collection and the configuration are also required to rebuild a
working installation.

For the complete backup model and restore procedure, see
[Backup and restore](../reference/operations/backup-restore.md).

## Prerequisites

- Database administrator access to the `sreview` database.
- Read access to the output collection and any extra collections.
- Read access to `/etc/sreview` and to the schedule and template sources.
- A backup destination outside the SReview host, or a separate volume.
- Enough space for the database dump and media archive.
- Encryption for backups that contain configuration credentials.

## Steps

### 1. Prepare the destination

Use a timestamped directory so multiple backups cannot overwrite each other:

```bash
stamp=$(date -u +%Y%m%dT%H%M%SZ)
backup=/srv/backups/sreview-$stamp
sudo mkdir -p "$backup"
```

Keep the destination off the host being backed up. A backup on the same disk
does not protect against disk failure or accidental deletion.

### 2. Dump the database

```bash
sudo -u postgres pg_dump -Fc sreview > "$backup/sreview-$stamp.dump"
```

`pg_dump` creates a consistent logical snapshot without stopping the
application, so the database does not need a maintenance window. `-Fc` writes
the custom archive format, which supports selective restore with
`pg_restore`. For a cluster-wide backup including roles and tablespaces, use
`pg_dumpall` instead; a database-only dump still requires the database role to
exist on the restore host.

If the database connection requires a password or a non-default host, use the
same connection settings that SReview uses in `dbistring`.

### 3. Archive the output collection

```bash
sudo tar -C /srv/sreview -czf "$backup/output-$stamp.tar.gz" output
```

Adjust the path if `outputdir` is elsewhere. If the output is in an S3 or
another object store, use bucket versioning, replication, or a separate backup
bucket instead of `tar`.

You do not need to stop the dispatcher for the media backup. The database and
the media collections do not have to be captured at the same instant. If a
job is running and the archive contains an incomplete output file, rerun that
transcode or upload after a restore.

Include any extra collections used for injection or publishing targets:

```bash
sudo tar -C /srv/sreview \
  -czf "$backup/extra-collections-$stamp.tar.gz" \
  publish
```

Only include directories that exist. If local input uploads are used for
injection, include the input collection or its `injected` prefix as well. The
intermediate collection can usually be regenerated from the raw recordings, so
it is normally not part of the minimum backup.

### 4. Archive configuration and templates

```bash
sudo tar -C /etc -czf "$backup/sreview-etc-$stamp.tar.gz" sreview
```

Also back up:

- the schedule source, if it is not inside `/etc/sreview` or reproducible from
  the conference system;
- credit, apology, email, and metadata templates not stored in
  `/etc/sreview`;
- any local helper scripts referenced by `cut_fixups`, upload actions, or
  state actions.

The configuration can contain database passwords, API keys, and S3
credentials. Encrypt the archive or store it on an access-controlled backup
volume.

### 5. Record checksums

```bash
cd "$backup"
sha256sum * > SHA256SUMS
```

Store `SHA256SUMS` with the backup and verify it after copying.

## Verify

Check that the database archive is readable and contains the expected schema:

```bash
sudo -u postgres pg_restore --list "$backup/sreview-$stamp.dump" | head
```

Check the media and configuration archives:

```bash
tar -tzf "$backup/output-$stamp.tar.gz" | head
tar -tzf "$backup/sreview-etc-$stamp.tar.gz" | head
```

Verify the checksums:

```bash
cd "$backup"
sha256sum -c SHA256SUMS
```

The definitive test is a restore into a disposable database and directory.
Do that periodically, not only after a failure. See
[Backup and restore](../reference/operations/backup-restore.md).

## Roll back

A backup does not modify SReview data. If the backup itself fails, remove the
incomplete timestamped directory and rerun the job; do not keep a partial
backup as if it were complete. Restoring a database and media backup is a
separate operation.

## Notes

- Back up the database, output collection, configuration, templates, and
  schedule source. The input collection is often owned by the recording system
  and must be backed up independently.
- The intermediate collection is usually reproducible by re-cutting. Do not
  rely on it as the only copy of anything.
- The database must be consistent; `pg_dump` provides that consistency. The
  media collections can be copied while jobs are running, and the database
  and media do not need to be captured at the same instant.
- For `direct` output storage, an incomplete output file can be rerun after a
  restore. It is not a reason to keep the database and directory in sync.
- For S3 output, use versioning, replication, or a separate backup bucket;
  `tar` only works for a mounted filesystem.
- Store backups off the SReview host and encrypt any archive containing
  credentials.
- Test a restore before you need it. A backup that has never been restored is
  unverified.
- The test used `pg_dump -Fc`, `tar`, and `sha256sum`.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Backup and restore](../reference/operations/backup-restore.md)
- [Security](../reference/operations/security.md)
- [Storage layouts](../reference/deployment/storage-layouts.md)
- [Storage sizing](../reference/deployment/storage-sizing.md)
- [Upgrade SReview and apply migrations](../reference/operations/upgrades.md)
- [Disaster recovery](../reference/operations/disaster-recovery.md)
