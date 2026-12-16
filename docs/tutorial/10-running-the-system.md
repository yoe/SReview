# 10. Running the system

**Goal:** understand what must run continuously, what runs periodically,
how to inspect the queue and the logs, how to recover a stuck talk, and how
to back up, upgrade, and protect an installation.

Chapter 9 covered day-to-day administration in the web interface. This
chapter is about keeping the pipeline moving. The lab uses Docker Compose
and runs most commands by hand; a production installation uses cron,
systemd, or a scheduler. The commands in the exercise work in the lab.

## 1. The processes

| Process | When it runs | What it does |
|---|---|---|
| `sreview-web` | Continuously | Serves the web interface and API. On startup it applies database migrations and can create the configured administrator. The lab's `web` container runs it. |
| PostgreSQL | Continuously | Stores the schedule, talks, states, progress, corrections, comments, users, and settings. The lab's `db` container runs it. |
| `sreview-dispatch` | Continuously | Polls the database, advances finished talks, and runs the command configured for their state. In the lab you start it manually. |
| `sreview-detect` | Periodically | Scans the input collection, records new or changed raw files, and sets talk progress according to the available recording time. |
| `sreview-import` | Periodically | Synchronizes the event schedule into the database. |
| State scripts | On demand | `sreview-cut`, `sreview-previews`, `sreview-transcode`, `sreview-upload`, `sreview-notify`, and the other commands run from `state_actions` through the dispatcher. |

The Debian package ships a cron entry for detection every thirty minutes:

```cron
*/30 * * * * sreview /usr/bin/sreview-detect
```

The installation guide recommends running the import from cron every half
hour as well. A staggered example is:

```cron
*/30 * * * * sreview /usr/bin/sreview-detect
5,35 * * * * sreview /usr/bin/sreview-import
```

The offset is not required. It just keeps the two scans from starting at the
same moment. Both commands find the system configuration when run as the
`sreview` user.

The dispatcher is a long-running service, not a cron job. The Debian package
ships a `sreview-dispatch` systemd unit; its packaged dependencies assume a
scheduler such as gridengine is present. If you do not use one, adapt the
unit or run the dispatcher under your own supervisor. See the
[installation guide](../how-to/install-single-host.md) for the packaged deployment layout.

The lab does not run cron. The `worker` container sleeps, and you start
`sreview-detect`, `sreview-import`, and `sreview-dispatch` with
`docker compose exec`.

## 2. A dispatcher cycle

`sreview-dispatch` loops forever. Between actions it sleeps for ten seconds.
Each loop it:

1. advances talks whose progress is `done` to the next state and sets their
   progress back to `waiting`;
2. finds talks in the configured active event that are in a state listed in
   `state_actions` and have progress `waiting`;
3. marks each selected talk's progress `scheduled` and runs the configured
   command;
4. waits while the state script sets progress to `running` and later `done`
   or `failed`;
5. repeats.

In the default no-scheduler mode, the dispatcher runs the state script
synchronously. That dispatcher is busy until the script returns, which is why
a long transcode can hold up other work on the same dispatcher.

The command template can use `$talkid`, `$room`, `$length`, and
`$output_dir`. The lab's actions redirect stdout and stderr to
`script-output`, which is why the dispatcher itself prints only a short
"Starting job" line.

The dispatcher does not inspect the exit status of the command it runs. The
state script is responsible for updating progress. If a script crashes
before doing that, the talk can remain `scheduled` or `running`; section 6
covers recovery.

Two configuration values matter for capacity:

- `query_limit` is the maximum number of jobs one dispatcher takes per loop.
  It defaults to 1.
- `state_actions` decides which states this dispatcher handles. A state
  without an entry is ignored by that dispatcher.

Without an external scheduler, run one dispatcher per CPU core on every
worker host, with a nonzero `query_limit`. With a Distributed Resource
Manager such as gridengine, SLURM, PBS, or Torque, run one dispatcher for the
whole installation and set `query_limit` to 0.

`dispatch_require_flags` and `dispatch_ignore_flags` let a dispatcher handle
only selected talks. They are useful for repairs: for example, exclude talks
with a repair flag from the normal dispatcher and run a second dispatcher
with its own configuration for those talks.

## 3. Detection and import

`sreview-detect` scans the input collection configured by `inputglob`:

```bash
docker compose exec worker sreview-detect --verbose
```

It inserts new raw files and updates the stored length when a file changes.
It sets a talk's progress to `done` when the detected recordings cover the
scheduled talk and its scheduled end has passed, subject to the five-second
tolerance from chapter 5. It sets progress to `running` when only partial
material exists. It does not move the talk's state; the dispatcher does that.

The full-coverage update also waits until twenty minutes after the scheduled
end. A talk that has just finished can therefore stay at progress `waiting`
for a short while even when its files are complete.

Useful options:

- `--verbose` prints each file and what happened to it.
- `--process-max=N` limits the number of files handled in one run.
- `--day-finished` moves talks that have some content but did not fill the
  full scheduled length. This is for the last talk of the day, when the
  recording stopped as soon as the speaker finished. Do not use it while a
  later talk is still being recorded.

Detection is safe to rerun. It is designed to update files that are still
being written.

`sreview-import` synchronizes the schedule:

```bash
docker compose exec worker sreview-import
```

It creates or updates events, rooms, tracks, speakers, talks, descriptions,
flags, and times. Talks that disappear from the schedule are marked
`ignored` while they are still in or before `waiting_for_files`; they return
to `waiting_for_files` if they reappear.

Import is also intended to be rerunnable. Give each speaker mapping a stable
`id` so repeated imports update the existing speaker rows.

!!! bug "YAML speaker IDs are ignored"

    The YAML parser does not currently expose a speaker `id`, so each import
    inserts a new speaker row even when the name and email are unchanged. The
    talk's speaker links remain correct, but the `speakers` table grows.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/29)

Because a missing talk is marked `ignored` while it is still waiting for
files, a temporarily empty or partial upstream schedule can hide talks until
the next complete import. They return automatically when they reappear in the
schedule, but check the export before you run import automatically.

!!! warning "Changing times or slugs after media work"

    `sreview-import` updates the talk row in place and does not reprocess
    existing media. Two changes are risky after the relevant step has run:

    - If a talk's start or end time changes after it has been cut, the
      existing reviewable video still has the old boundaries. The review
      corrections were made against that old cut too, so they can be widely
      off for the new schedule times. Re-cut or reset the talk and tell the
      reviewers, or leave processed talks' times alone.
    - If a talk's slug changes after it has been published, the uploaded
      output file still has the old name, while `/released` builds its video
      path from the current slug. The metadata can therefore point to a
      filename that was never published. Re-transcode and re-upload the talk,
      update the published file, or keep the slug stable.

    Both changes are safe before the relevant media work. The system treats
    these cases as unlikely in normal operation and import does not guard
    against them; the administrator should be aware of the risk.

Neither command cuts or transcodes video. They update the database; the
dispatcher runs the media work.

## 4. Inspecting state and progress

The first thing to check is the talk table:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks order by id;"
```

The current lab should show the quickstart talk in `done`, the second talk
waiting with progress `running`, and the workshop talk in `preview`:

```text
 id |       title       |       state       | progress
----+-------------------+-------------------+----------
  1 | A quickstart talk | done              | waiting
  2 | A second talk     | waiting_for_files | running
  3 | A workshop talk   | preview           | waiting
```

The job progress values are:

| Progress | Meaning |
|---|---|
| `waiting` | Ready for the dispatcher, or waiting for a human or external event. |
| `scheduled` | The dispatcher selected the talk and is about to run its state action. |
| `running` | The state script is working. |
| `done` | The script or external event finished; the dispatcher can advance the state. |
| `failed` | The last step failed; inspect the logs and recover. |

The talks table also has `perc`, `current_step`, and `total_steps`, updated
by long-running state scripts, mainly transcoding. They are useful for a
progress display but are not the source of truth for whether a job finished.
The state, progress, and script log are.

The web overview shows the same state and progress columns, with filters
for state, progress, room, track, and date. Use it for a quick view; use SQL
when you need the exact row or the progress counters.

## 5. Logs and script output

There are three different logs to distinguish:

1. **Container or service logs:** web and database output. Use
   `docker compose logs -f web db` in the lab, or
   `journalctl -u sreview-web -f` on a Debian system.
2. **The dispatcher's own output:** the terminal where you run
   `sreview-dispatch`, or its journal in production. It prints each poll and
   each job it starts.
3. **Per-state script output:** the files written by the `state_actions`
   redirection. In the lab they are in:

   ```text
   docs/examples/quickstart/quickstart-lab/script-output/
   ```

   The lab names them `cut.<id>.out`, `cut.<id>.err`,
   `preview.<id>.out`, `preview.<id>.err`, `trans.<id>.out`,
   `trans.<id>.err`, and so on. Look at the error file first, then the
   matching output file.

The lab dispatcher may print:

```text
commit ineffective with AutoCommit enabled
```

That is a DBI warning from the dispatcher's transaction handling. It has not
stopped the jobs in the tested lab; check the state and script output rather
than treating the warning itself as a failure.

`timeout` returns exit status `124` when it stops the dispatcher. That is
expected for the timed commands in this tutorial; it is not a dispatcher
error. In production the dispatcher is not run under `timeout`.

Cron usually mails command output to the `sreview` user, or writes it to the
system journal depending on the cron implementation. Redirect detect and
import output to a file if you want a predictable log.

## 6. Common stuck states

| What you see | What to check | What to do |
|---|---|---|
| `waiting_for_files` with progress `running` | Detection found some content but not enough. | Wait for the rest, run `sreview-detect --day-finished` for the last talk of the day, or move it to `cutting` manually as described in chapter 5. |
| `cutting`, `generating_previews`, or `transcoding` with progress `running` | The state script may still be working, or it may have crashed. | Check the matching `.err` file. If the process is gone, fix the cause and set progress back to `waiting`. |
| A nonterminal state with progress `done` | The dispatcher is not running or is watching another event. | Start or restart the dispatcher; check `event` and `query_limit`. |
| `preview` with progress `waiting` | A human has not completed the required review round. | This is not stuck. Open the review page. |
| `preview` with progress `done` | The talk was approved and is waiting to be advanced. | Start the dispatcher; it should move to `transcoding`. |
| A state with no `state_actions` entry | This dispatcher ignores that state. | Configure an action, or use `sreview-skip` when the stage should be skipped. |
| `publishing` or `removing` with progress `waiting` | The published URL or headers do not match `published_headers`. | Fix the URL, headers, or configuration; or remove the headers check if it is not wanted. |
| Progress `failed` | A state script recorded a failure. | Read the log, fix the cause, and set progress to `waiting`. |
| A talk marked `ignored` after import | It disappeared from the schedule. | Re-import when it reappears, or change its state in the overview. |
| The dispatcher runs but picks nothing | Wrong active event, flags excluded, progress not `waiting`, or no matching state action. | Check `event`, `dispatch_require_flags`, `dispatch_ignore_flags`, and the row's state and progress. |

Recover a stuck talk through the overview **Edit** dialog first. It shows the
state and progress together and avoids a typo. For scripted recovery, the
minimal change is usually:

```sql
UPDATE talks SET progress = 'waiting' WHERE id = <talkid>;
```

Only do that after the failing script has exited and you have fixed the
cause. Setting progress to `done` does not run the next step; it only makes
the dispatcher advance the state. `sreview-skip` is the supported way to mark
a stage complete intentionally. Do not use it to bypass work by accident,
especially for `preview` or `transcoding`.

If a talk is in a state with no action, it waits forever by design. That is
how individual dispatchers can be limited to specific stages.

## 7. Backups

A usable backup contains more than the database:

- the PostgreSQL database;
- the configuration file and any credit or metadata templates;
- the input collection, if the raw recordings are not stored elsewhere;
- the output collection; it can be regenerated from the input collection, the
  configuration, and the database, but doing so requires transcoding again
  and can take a long time. Backing it up is still recommended;
- the script-output logs, if you need the history;
- the intermediate collection is optional; it can be regenerated, but the
  media files can be large.

For the lab, dump the database with `pg_dump`:

```bash
mkdir -p backups
docker compose exec -T db pg_dump -U sreviewuser -d sreviewdb -Fc \
  > backups/sreview-$(date +%F).dump
```

Verify that the dump is readable:

```bash
docker compose exec -T db pg_restore -l < backups/sreview-$(date +%F).dump | head
```

Copy the media and configuration separately, for example with `rsync` in
production or a tar archive in the lab. Do not copy the live PostgreSQL data
directory; use `pg_dump` or a PostgreSQL-aware backup.

The database and the input media must be captured together. A database dump
that points at raw files you did not back up cannot restore a working talk.
The output can be regenerated, but keeping it saves the long transcode. Stop
the dispatcher, or otherwise quiesce changes, while you take a consistent
database-and-media backup. Test a restore on a scratch database or instance
before you rely on the backup.

Backups contain password hashes, review nonces and URLs, and the database
credentials and secrets from the configuration. Store them with restricted
permissions, encrypt them off-host, and apply a retention policy.

The lab's `reset.sh` is not a backup: it removes the Docker volume and the
lab directory.

## 8. Upgrades and secrets

An upgrade should follow this order:

1. Back up the database, configuration, and media.
2. Read the release notes or changelog, especially for database changes.
3. Stop the dispatcher so no job runs during the upgrade.
4. Update the code or packages and restart the web service.
5. Check that the web interface starts and the migrations complete.
6. Restart the dispatcher and run one talk through a safe state; confirm the
   queue and logs.

The web service applies the database migrations on startup. In the Docker
lab, a rebuild does that when the new `web` container starts:

```bash
docker compose up -d --build
```

The PostgreSQL volume survives that command; `reset.sh` does not. On a Debian
installation, upgrade the packages and restart `sreview-web`. Check the web
and dispatcher journals if a migration or startup step fails.

Secrets need the same care:

- `secret` encrypts session cookies. The web interface refuses to start with
  the built-in placeholder. The lab uses `INSECURE_DEV_SECRET`; replace it in
  production.
- `api_key` authorises API clients. The lab uses `devkey`; use a random value
  and rotate it when a client is lost.
- The database password is part of `dbistring`.
- S3 credentials, SFTP credentials, and email settings are secrets too.
- Environment variables such as `SREVIEW_*` override the configuration file;
  the precedence is described in [chapter 2](02-lab-setup.md).

Keep the configuration file out of version control and readable only by the
SReview service account. Rotating `secret` invalidates existing sessions;
rotating `api_key` breaks clients that still use the old key. Back up the
old values securely before rotating so you can roll back a broken client.

## Exercise

1. Make sure no dispatcher is running. If you started one in another
   terminal, stop it with Ctrl-C.
2. Queue the workshop talk by setting its state and progress directly:

   ```bash
   docker compose exec db psql -U sreviewuser -d sreviewdb \
     -c "update talks set state='cutting', progress='waiting' where id=3;"
   ```

3. Confirm that it is queued and that nothing is processing it:

   ```bash
   docker compose exec db psql -U sreviewuser -d sreviewdb \
     -c "select id, title, state, progress from talks where id=3;"
   ```

   Expected: `cutting` with progress `waiting`.

4. Start the dispatcher in one terminal:

   ```bash
   docker compose exec worker timeout 60 sreview-dispatch
   ```

   You can stop it earlier with Ctrl-C once the talk returns to `preview`.
   The timeout only keeps the command bounded.

5. In a second terminal, run the query a few times while the dispatcher
   works:

   ```bash
   docker compose exec db psql -U sreviewuser -d sreviewdb \
     -c "select id, title, state, progress from talks where id=3;"
   ```

   The talk's progress will pass through `waiting`, `scheduled`, `running`,
   and `done`, and its state through `cutting`, `generating_previews`,
   `notification`, and `preview`. Depending on when you query, you may not
   catch every intermediate value. The dispatcher sleeps for ten seconds
   between polls, so the whole sequence takes a few polls.

6. Check the state after the dispatcher stops. If the talk is in `preview`
   with progress `waiting`, continue. If it is still in
   `generating_previews` with progress `done`, or in another nonterminal
   state with progress `done`, start the dispatcher again. A `done` progress
   is normal: the next dispatcher loop advances it.

7. Confirm that the workshop talk ends in `preview` with progress `waiting`:

   ```bash
   docker compose exec db psql -U sreviewuser -d sreviewdb \
     -c "select id, title, state, progress from talks where id=3;"
   ```

8. Inspect the new script output:

   ```bash
   ls -lt docs/examples/quickstart/quickstart-lab/script-output | head
   ```

   The `cut.3.*` and `preview.3.*` files should have new timestamps.

9. Take a database backup and verify that the dump is readable:

   ```bash
   mkdir -p backups
   docker compose exec -T db pg_dump -U sreviewuser -d sreviewdb -Fc \
     > backups/sreview-$(date +%F).dump
   docker compose exec -T db pg_restore -l \
     < backups/sreview-$(date +%F).dump | head
   ```

## Checkpoint

You should be able to show:

- the web, database, dispatcher, detect, and import roles;
- the difference between a continuous dispatcher and periodic cron jobs;
- a queued talk in `cutting` with progress `waiting`;
- progress moving through `scheduled`, `running`, and `done`;
- the state returning to `preview` after the dispatcher runs;
- new `cut.3.*` and `preview.3.*` output files;
- a database dump that `pg_restore -l` can read;
- an explanation of what is in a complete backup and what is not;
- the upgrade order and why the database backup comes first;
- the production expectations for `secret`, `api_key`, and the database
  password.

## If it went wrong

### The dispatcher picks up nothing

Check the active event first. The dispatcher processes only the event named
in its `event` configuration. Then check that the talk's state is in
`state_actions`, that its progress is `waiting`, and that
`dispatch_require_flags` or `dispatch_ignore_flags` do not exclude it.

### The dispatcher stops at `cutting` with progress `done`

The timeout stopped it before the next poll. Start it again. A `done`
progress is not a failure; it is the signal for the dispatcher to advance the
state.

### The dispatcher stops at `generating_previews` with progress `done`

This is the same one-poll-behind situation. Start the dispatcher again, or
run it without a short timeout and stop it with Ctrl-C once the talk is in
`preview`.

### A state script stays `running` forever

The process may still be working, or it may have died without updating
progress. Check the matching `.err` and `.out` files. If no process is
running, fix the cause and set progress to `waiting`.

### Detection leaves a talk in `waiting_for_files`

The detected material does not cover the scheduled talk. Wait for the rest,
or use `--day-finished` for the last talk of the day. Do not use
`--day-finished` while later talks are still recording.

### Import creates duplicate speakers

Each speaker mapping should have a stable `id`, so a re-import should update
the existing row. Duplicate rows mean the speaker IDs are not being used.

### Publishing or removal never completes

Check `eventurl_format` and `published_headers`. The dispatcher sends a HEAD
request to the talk's event URL and waits for the configured status and
headers. If the URL or headers are wrong, the talk stays in `publishing` or
`removing`.

### The web service will not start

Check its logs. A common production error is the default `secret`; the web
interface refuses to start until it is replaced. Also check the database
connection and whether migrations completed.

### The backup file is empty

`pg_dump` writes errors to stderr while the redirection writes stdout. Run
the command without the redirect once to see the error, and check the
database name, user, and password in `dbistring`.

### The upgrade fails

Restore the database backup and the matching code or image version. Do not
run the new dispatcher against a partially migrated database while you
investigate.

## What you learned

- The web service and database run continuously; detect and import run
  periodically; the dispatcher runs continuously and invokes state scripts.
- The dispatcher advances finished talks and picks only `waiting` progress
  for states in `state_actions`.
- State scripts, not the dispatcher's exit status, update progress.
- The ten-second polling interval and the `query_limit` explain why work
  sometimes appears to wait.
- Logs come from the web service, the dispatcher, and the per-state files in
  `script_output`.
- Most stuck states are fixed by reading the error log and setting progress
  back to `waiting` after the cause is fixed.
- A backup must include the database, configuration, and media, and it
  should be restore-tested.
- Upgrades apply database migrations on web startup; back up first and be
  prepared to roll back both code and data.
- Development secrets and passwords must not be reused in production.

## Next

The next chapter covers adapting the installation to a real event: small,
medium, and large deployments, storage and notification choices, and where
to go next. Keep the lab and the working workshop preview.

For more detail, see the
[`sreview-detect`](../reference/cli/sreview-detect.md),
[`sreview-import`](../reference/cli/sreview-import.md), and
[`sreview-dispatch`](../reference/cli/sreview-dispatch.md) references, the
[state machine](../reference/state-machine.md), and the
[configuration reference](../reference/configuration/all-options.md).
