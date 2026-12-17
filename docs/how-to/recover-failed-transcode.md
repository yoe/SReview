# Recover from a failed transcode

**Goal:** diagnose a failed or stuck transcode and run it again successfully.

**Audience:** system administrators.

## When to use this

Use this when a talk has `progress = 'failed'`, has produced no output after a
transcode, or has been stuck in `transcoding` for much longer than a normal
job. Fix the cause before retrying; resetting the state without fixing the
failure only repeats it.

For the surrounding state and progress model, see
[Monitoring and health checks](../reference/operations/monitoring.md) and the
[state machine](../reference/state-machine.md).

## Prerequisites

- Access to the SReview database.
- Access to the configured `script_output` directory.
- A working cut in the talk's intermediate collection.
- Permission to edit `/etc/sreview/config.pm` and run `sreview-transcode`.
- The configured credit, profile, and output settings.

## Steps

### 1. Find the failed or stuck talk

```bash
sudo -u postgres psql -d sreview -c \
  "select talks.id, talks.title, talks.state, talks.progress, talks.comments
   from talks
   join events on events.id = talks.event
   where events.name = 'testevent'
     and talks.progress = 'failed'
   order by talks.id;"
```

For a transcode that is still marked as running, check its progress fields:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, title, perc, current_step, total_steps, progress
   from talks
   where state = 'transcoding'
   order by id;"
```

A percentage that has not moved for much longer than a comparable talk may be
stuck on CPU, storage, or a failing command.

### 2. Read the job output

The default state actions write the transcode output below `script_output`:

```text
<script_output>/trans.<talkid>.out
<script_output>/trans.<talkid>.err
```

Read both files for the affected talk. Also check the dispatcher journal:

```bash
journalctl -u sreview-dispatch --since '1 hour ago'
```

If a scheduler or DRM ran the job, read its job log and the configured
stdout/stderr paths instead.

### 3. Identify the cause

Check the common causes in the transcode reference:

- the cut's `main.mkv` is missing from the intermediate collection;
- `preroll_template` is missing, or neither `postroll_template` nor `postroll`
  is set;
- an output profile or `input_profile` cannot be resolved;
- the credit dimensions or encoding do not match the cut;
- the output collection is not writable;
- `workdir` or the output filesystem is full;
- the external encoder command failed.

The [transcoding reference](../reference/media-processing/transcoding.md#common-failures)
lists the error messages and fixes for these cases.

### 4. Fix the cause

Correct the configuration, restore the missing intermediate file, or free the
required space. For a credit or profile problem, test the setting on one talk
before processing the rest of the event.

Do not delete the cut's `main.mkv` to "reset" the job; it is the input for the
transcode.

### 5. Reset the state and retry

Set the talk back to `transcoding` through the overview, or use SQL when the
web interface cannot reach the talk:

```bash
sudo -u postgres psql -d sreview -c \
  "update talks
   set state = 'transcoding', progress = 'waiting'
   where id = <talkid>;"
```

Confirm that no transcode process is still running for the talk before
resetting it. Then run the dispatcher, or run the command directly:

```bash
sudo -u sreview sreview-transcode <talkid>
```

The command overwrites the output files for the configured profiles.

## Verify

Check that progress is `done` and the talk advanced:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress, comments
   from talks where id = <talkid>;"
```

Check the output file and its duration:

```bash
ffprobe -v error -show_entries format=duration -of default=nw=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.webm
```

The duration should include the cut plus the configured credit segments. If
the talk had a stale failure comment, clear it after a successful retry:

```bash
sudo -u postgres psql -d sreview -c \
  "update talks set comments = null where id = <talkid>;"
```

Then review the output through the normal review or final-review path.

## Roll back

Restore the previous configuration and re-transcode if the fix makes the
output worse. The previous output files are overwritten per profile; if you
need to keep a working version, copy it aside before retrying.

If the failure was caused by a transient external condition, wait for it to
clear and retry once; repeated retries without a fix only consume resources.

## Notes

- Fix the cause before resetting `progress`; a state reset alone repeats the
  same failure.
- Do not reset a talk while a transcode process is still running for it.
- The cut's `main.mkv` is the transcode input; keep it until the output has
  been reviewed.
- Failed jobs can leave partial output files. Re-running the transcode
  overwrites the configured profiles.
- The test simulated a failed progress value, fixed the credit configuration,
  and reran the transcode with the `copy` profile; the output completed with a
  30.13-second duration.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Inspect and repair a stuck job](repair-stuck-job.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [Monitoring and health checks](../reference/operations/monitoring.md)
- [State machine](../reference/state-machine.md)
- [`sreview-transcode`](../reference/cli/sreview-transcode.md)
- [Configure opening and closing credits](opening-closing-credits.md)
- [Use a custom output profile](custom-output-profile.md)
