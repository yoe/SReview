# Upgrades and database migrations

**Audience:** administrators who upgrade SReview or move an existing database
to a new release.

SReview embeds its database schema in `SReview::Db` as Mojo::Pg migrations.
The web application applies pending migrations at startup, and
`sreview-config --action=initdb` applies them explicitly.

## Before upgrading

1. Back up the database and configuration.
2. Back up the output collection if it is not already protected.
3. Stop `sreview-dispatch` so no new jobs start during the upgrade.
4. Let running jobs finish, or accept that they may need to be rerun.
5. Note the current package or source version.

A logical database dump is sufficient for the database. Media backups can
follow the relaxed rules in [backup and restore](backup-restore.md).

## Applying migrations

The explicit command is:

```bash
sreview-config --action=initdb
```

It reads the active configuration, connects to `dbistring`, and works with
two migration sets from `SReview::Db`:

- `init`: the initial schema and the later table migrations;
- `code`: the stored procedures.

The upgrade order is deliberate: SReview first migrates `code` down to zero,
then migrates `init` up to the latest schema, then migrates `code` back up to
the latest procedures.[^code-order]

[^code-order]: PostgreSQL can block a table change while a stored procedure
    depends on that table. Rolling the procedures back first avoids that class
    of upgrade failure. This is an internal implementation detail; you do not
    need to manage it manually.

The temporary rollback of `code` is part of the upgrade. To return to an
earlier release, use the matching database backup.

The `sreview-web` service also runs the migration at startup. Running
`initdb` explicitly is still preferable during an upgrade, so a failed
migration is visible before the web service starts.

## Upgrading Debian packages

A normal package upgrade installs the new files and runs the package
maintainer scripts. The master package's dbconfig-common script runs
`sreview-config --action=initdb`, so schema changes are applied as part of
the upgrade.

For a controlled upgrade:

```bash
systemctl stop sreview-dispatch
apt upgrade sreview-common sreview-master sreview-web sreview-encoder sreview-detect
sreview-config --action=initdb
systemctl start sreview-web sreview-dispatch
```

Adjust service names or package selection to the host's role.

## Mixed versions

Database migrations can make an old worker or web process incompatible with
the new schema. Do not run mixed SReview versions against the same database
for longer than necessary.

During an upgrade:

1. stop dispatchers so no new jobs are submitted;
2. upgrade the database and the master/web hosts;
3. upgrade every encoder and detection host;
4. confirm the configuration and collections still match;
5. restart dispatchers and workers.

If an external scheduler still has queued jobs from the old version, let them
finish before switching the dispatcher and workers to the new version, or
expect to rerun them.

## Configuration changes

New releases may add configuration options. `sreview-config --action=update`
rewrites the configuration file with the known options and defaults, but it
also removes custom comments. Prefer editing `/etc/sreview/config.pm`
directly unless you want the generated file.

The configuration file is Perl code. Review the diff after any automatic
rewrite, especially collection paths, templates, state actions, and secrets.

## Checking the schema

Mojo::Pg records applied migrations in the `mojo_migrations` table:

```sql
SELECT name, version FROM mojo_migrations ORDER BY name, version;
```

The `init` and `code` rows should reflect the release you installed. If a
migration failed, the application may still start but later operations can
fail on missing columns or types.

## Rolling back

To roll back to an earlier release:

1. stop the services;
2. restore the database backup;
3. reinstall the previous packages or source version;
4. restore the matching configuration;
5. start the services;
6. rerun any jobs that were lost during the failed upgrade.

Media files do not usually need to be rolled back. If a newer version wrote
output in a layout the old version does not understand, restore that part of
the output collection or regenerate it.

## Common failures

- **The migration fails.** Check the database log, disk space, and whether
  the database user can create types and extensions.
- **The web service starts but later queries fail.** Run
  `sreview-config --action=initdb` and inspect `mojo_migrations`.
- **An old worker cannot process jobs.** Upgrade all hosts; do not leave a
  mixed-version fleet running against the new schema.
- **Package upgrade does not migrate.** Run `initdb` manually and check the
  master package's dbconfig-common output.
- **Configuration lost custom settings.** Restore the previous
  `/etc/sreview/config.pm` from backup and apply the needed new options by
  hand.
- **A job fails after the upgrade.** Check its command output; a schema or
  configuration change may require the job to be rerun.

## See also

- [Backup and restore](backup-restore.md)
- [Debian packages](../deployment/debian-packages.md)
- [Systemd services and cron](../deployment/systemd.md)
- [Configuration sources and precedence](../configuration/index.md)
- [Add a database migration](../../developer/database-migrations.md)
