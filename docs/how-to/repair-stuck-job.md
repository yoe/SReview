# Inspect and repair a stuck job

**Goal:** find out why a talk is not progressing and safely restart or reset
the job.

**Audience:** system administrators.

## When to use this

Use this when a talk stays in `running` with no active process, remains in
`scheduled` without a scheduler picking it up, stays in `publishing` or
`removing`, or reaches `done` without the dispatcher advancing it.

This is different from a job that ran and failed. For a failed transcode,
fix the command error and follow
[Recover from a failed transcode](recover-failed-transcode.md).

## Prerequisites

- Access to the SReview database.
- Access to the dispatcher, scheduler, or DRM that runs the job.
- Access to the configured `script_output` directory.
- Permission to reset the talk's state or progress.

## Steps

### 1. Inspect the talk

```bash
sudo -u postgres psql -d sreview -c \
  "select id, title, state, progress, current_step, total_steps, perc
   from talks
   where id = <talkid>;"
```

`state` is the pipeline position. `progress` is the status of the current
step. A talk in `preview` waiting for a reviewer is not a stuck job.

### 2. Check the worker path

Check the dispatcher and scheduler:

```bash
systemctl is-active sreview-dispatch
journalctl -u sreview-dispatch --since '1 hour ago'
```

If a Grid Engine, Slurm, Kubernetes, or other scheduler runs the commands,
check its queue and job log as well. A talk in `scheduled` is not stuck if the
scheduler has not been given a worker yet.

Check whether a media process is actually running for this talk:

```bash
ps -eo pid,etime,pcpu,cmd | grep -E 'sreview-(cut|previews|transcode|notranscode|upload|inject)' | grep -v grep
```

### 3. Read the job output

The default actions write stdout and stderr below `script_output`:

```text
<script_output>/cut.<talkid>.out
<script_output>/cut.<talkid>.err
<script_output>/preview.<talkid>.out
<script_output>/preview.<talkid>.err
<script_output>/trans.<talkid>.out
<script_output>/trans.<talkid>.err
```

Read the files for the affected talk and the corresponding scheduler log.

#### Cut layout JSON

`sreview-cut` prints the intended cut layout near the start of its output,
before the ffmpeg commands:

```text
Video fragments:
================
[{"talkid":1,"raw_filename":"main/2026-06-01/13:00:00.mp4",
  "raw_length":"20.000000","raw_length_corrected":"20.000000",
  "fragment_start":"0.000000","rawid":11}]
```

Inspect the values:

- `fragment_start` positions must be inside the raw file and in order.
- `raw_length_corrected` values should be positive and should add up to about
  the intended talk length.
- `raw_filename` must identify an existing raw file.
- The fragment for the talk should have the expected `talkid`.

A common cut failure is a bad correction that produces a very short, zero, or
negative-length fragment. SReview is intended to reject invalid lengths, but
do not assume it always does. If the JSON shows impossible timing, fix the
talk's corrections or start/end times instead of rerunning the cut unchanged.

!!! warning "Very short or negative cut output"

    Check the layout JSON when a cut produces an unexpectedly short file or
    fails while extracting fragments. A correction that moves the start past
    the end, or a fragment outside the raw recording, can produce an invalid
    cut. Correct the review corrections or schedule times first.

Some ffprobe or libavformat versions report incorrect durations for certain
files. The layout JSON can then show absurd values, such as fragment data
beyond the end of the raw file. Before changing corrections, try a different
duration source:

```perl
$canonical_duration = 'video';   # or 'audio'; 'container' is the default
```

`canonical_duration` tells `Media::Convert::Asset` which probed duration to
trust. Changing it does not update existing `raw_files` rows, so re-probe the
affected files before re-cutting. See
[Force a raw-file reprobe](reprobe-raw-files.md). This is a workaround for a
probing bug, not a fix for genuinely wrong corrections or start/end times.

### 4. Classify the stall

| Symptom | Likely cause | Action |
|---|---|---|
| `scheduled` for a long time | Dispatcher or DRM not running, queue full, or wrong event | Start/fix the dispatcher or scheduler; check the event |
| `running` with no process | Stale progress after a crash or killed worker | Reset progress and retry the step |
| `running` with a process | Job is still working | Wait or inspect CPU, I/O, and its log |
| `done` in a non-terminal state | Dispatcher is not advancing the event | Start the dispatcher or fix the event selection |
| `publishing` / `removing` | External upload, URL, or removal action is incomplete | Check the external destination and action log; do not reset blindly |

### 5. Repair the job

If a process is still running, do not reset it; wait or stop the worker
cleanly first.

For a stale `running` or a stuck `scheduled` job whose worker is gone, set the
talk back to the step's waiting state. Use the overview where possible. The
equivalent SQL is:

```bash
sudo -u postgres psql -d sreview -c \
  "update talks
   set state = 'transcoding', progress = 'waiting'
   where id = <talkid>;"
```

Use the state that matches the step you want to retry, such as `cutting`,
`generating_previews`, or `transcoding`. Then run the command directly:

```bash
sudo -u sreview sreview-transcode <talkid>
```

Or let the dispatcher pick it up. For a missing dispatcher, start it:

```bash
sudo systemctl start sreview-dispatch
```

For `publishing` or `removing`, check the external URL or file first. If the
action completed but the state did not advance, the dispatcher may simply need
to run; do not delete the output or rerun the action until you know its state.

## Verify

Check that progress moves and the talk advances:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress, current_step, total_steps
   from talks where id = <talkid>;"
```

Check the job output for a new run and confirm that only one worker is active
for the talk. For a transcode, check the output file and its duration with
`ffprobe`.

## Roll back

Resetting a state is the repair. If the reset was wrong, stop the worker and
restore the previous state and progress values. Do not reset a job while its
process is still running, and do not run a command manually while the
dispatcher is also processing the same talk.

## Notes

- A talk in `scheduled` may be waiting normally for a DRM worker; check the
  scheduler before treating it as stuck.
- For `sreview-cut`, inspect the `Video fragments:` JSON at the start of the
  log. Invalid corrections can produce a very short or negative-length cut.
- If the JSON shows impossible values, try `$canonical_duration = 'video'` or
  `'audio'` and re-probe the affected raw files before re-cutting; see
  [Force a raw-file reprobe](reprobe-raw-files.md).
- `progress = 'running'` alone does not prove a process exists. Check `ps` and
  the scheduler queue.
- `progress = 'done'` in a non-terminal state usually means no dispatcher is
  advancing the event.
- Resetting progress without fixing the cause repeats the stall.
- Running a command manually while the dispatcher is active can create two
  workers for the same talk.
- For external publishing or removal, check the destination before resetting;
  duplicate uploads or removals can be worse than a short delay.
- The test simulated a stale `running` progress with no process, reset it to
  waiting, and ran `sreview-notranscode` successfully.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Recover from a failed transcode](recover-failed-transcode.md)
- [Monitoring and health checks](../reference/operations/monitoring.md)
- [State machine](../reference/state-machine.md)
- [`sreview-dispatch`](../reference/cli/sreview-dispatch.md)
- [Change the active event](change-active-event.md)
