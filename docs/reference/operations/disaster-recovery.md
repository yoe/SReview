# Disaster recovery

**Audience:** administrators who need to recover an SReview installation after
data loss, a failed host, or a bad upgrade.

Disaster recovery is mostly about knowing which data is irreplaceable and
which can be regenerated. The input collection is the only data SReview
cannot recreate; the database holds all workflow state; output files are
valuable but can be re-encoded if the input survives.

## Recovery objectives

Decide these before an incident:

| Objective | Meaning |
|---|---|
| RPO | How much recent data you can lose. Database dumps and media backups set this. |
| RTO | How quickly review and publishing must work again. |

A small event may accept losing a day of comments. A conference with a strict
publishing deadline may not.

## What is irreplaceable

| Data | Recoverable? | Recovery source |
|---|---|---|
| Input recordings | No | Recording system or input backup |
| Configuration and templates | No, unless backed up | Configuration backup |
| Schedules | Usually | Upstream schedule or backup |
| Database | No, unless backed up | PostgreSQL dump or WAL archive |
| Output videos | Expensive | Output backup or re-run the pipeline |
| Intermediate files | Yes | Re-run cutting and previews |
| Published copies | Depends | Upload destination or output backup |

## First response

1. Stop the dispatcher to prevent new jobs from starting.
2. Preserve the input collection; do not delete or overwrite raw files.
3. Note what failed and when.
4. Check the latest database and media backups, and whether they are readable.
5. Decide whether to restore in place or rebuild on another host.
6. Tell reviewers and publishers what is unavailable.

Avoid running migrations, resetting talks, or deleting collections until the
backup situation is understood.

## Scenario: database lost or corrupted

1. Stop `sreview-web` and `sreview-dispatch`.
2. Create a fresh database and the `pgcrypto` and `plpgsql` extensions.
3. Restore the latest dump, or perform point-in-time recovery from WAL if
   configured.
4. Restore the matching configuration.
5. Start the web service and verify `/overview` and `/released`.
6. Start the dispatcher and check that stuck talks advance.

Talks whose state was lost can be re-imported from the schedule, but
corrections, reviews, comments, and users that were not in the backup are
gone.

## Scenario: output collection lost

If the input recordings survive:

1. restore the database and configuration;
2. restore or recreate the intermediate collection by re-running the pipeline;
3. re-run transcoding and uploading for affected talks.

This can take hours or days. Prioritise talks that are about to be published.

If the input is also lost and no output backup exists, those videos are
unrecoverable.

## Scenario: input collection lost

This is the worst case. Without a recording-system backup, SReview cannot
recreate the talk.

Search for:

- copies on recording hosts or camera media;
- intermediate cut files that contain the usable talk;
- output files;
- copies already published to an external site.

If only the output survives, the talk can be published but not re-cut. If only
intermediate files survive, they may allow a partial recovery.

## Scenario: web host lost

1. Rebuild the host or point DNS at a replacement.
2. Install the same SReview version and packages.
3. Restore `/etc/sreview/config.pm` and templates.
4. Mount or connect the collections.
5. Restore the database if it was on the same host.
6. Start `sreview-web` and the reverse proxy.

The web host has no unique state beyond the configuration; the database and
collections hold the data.

## Scenario: encoder or dispatcher host lost

1. Rebuild the host with `sreview-common` and `sreview-encoder`.
2. Restore the configuration.
3. Mount the collections and `workdir`.
4. Start or re-enable the dispatcher or scheduler worker.

Jobs that were running on the lost host may be left in `scheduled` or
`running`. Check their progress and rerun the stage if needed.

## Scenario: scheduler outage

With Grid Engine or another scheduler down:

- the dispatcher may keep submitting jobs that never run;
- talks can remain in a transient state;
- workers may be idle.

Stop the dispatcher until the scheduler is healthy, or switch temporarily to
the no-scheduler mode with a suitable `query_limit`.

## Scenario: configuration or template loss

Restore `/etc/sreview/config.pm` and the referenced template files from
backup. After restoring:

- verify `dbistring`, `event`, collection paths, and `accessmethods`;
- verify credit, metadata, and email templates;
- run `sreview-config --action=dump` and compare the important values;
- restart the web service and dispatcher.

A missing credit template can stop transcoding; a missing email template can
stop notifications.

## Scenario: credential leak

1. Rotate the session `secret`, which logs users out.
2. Rotate `api_key` and update integrations.
3. Rotate database passwords and update `dbistring`.
4. Rotate S3 and SFTP credentials.
5. Rotate TLS keys if they were exposed.
6. Review logs for unexpected access.
7. Treat leaked review links as exposed talks.

## Testing recovery

A backup is not useful until it has been restored at least once. Test:

- restoring the database into a scratch instance;
- restoring a sample of input and output files;
- starting the web service against the restored database;
- opening a review page and checking preview playback;
- running `sreview-detect` without creating duplicate raw files;
- running one media command on a test talk.

Record how long the restore takes; that is your realistic RTO.

## Common failures

- **The database dump restores but the application fails.** Missing
  extensions, wrong `dbistring`, or a schema version mismatch.
- **Restored media is not found.** Collection roots or relative names differ.
- **The dispatcher immediately reprocesses everything.** Restored progress and
  state were older than expected; check which talks are actually pending.
- **Output files are missing.** The output collection was not in the backup.
- **Only broken or partial videos remain.** Re-run the stage from the input if
  it survives.
- **The old host comes back with stale data.** Keep it offline until its
  database and collections are reconciled with the replacement.
- **Credentials still work after the incident.** Rotate every secret that may
  have been exposed.

## See also

- [Backup and restore](backup-restore.md)
- [Monitoring and health checks](monitoring.md)
- [Security](security.md)
- [Upgrades and migrations](upgrades.md)
- [Storage layouts](../deployment/storage-layouts.md)
- [Systemd services and cron](../deployment/systemd.md)
