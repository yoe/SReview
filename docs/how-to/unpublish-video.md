# Unpublish a video after final review

**Goal:** remove a published video after final review finds a problem and
return the talk to the review pipeline.

**Audience:** system administrators and event organisers.

## When to use this

Use this when the final reviewer opens the final-review page and finds a
problem with the published video: wrong start or end, broken audio or video,
missing credits, or another issue that requires reprocessing.

Final review normally happens at `/f/<nonce>` in the `finalreview` state.
Choosing that the video has problems moves the talk to `remove`, which runs
the removal actions and then returns the talk to `waiting_for_files`.

## Prerequisites

- A working final-review page and notification flow.
- `remove_actions` configured for the destination that actually serves the
  published video.
- A `state_actions->{remove}` entry that runs `sreview-upload ... remove`.
- `output_profiles` and `output_subdirs` matching the published files.
- `published_headers` and `eventurl_format` if the dispatcher should wait for
  the public URL to disappear.
- A backup or separate copy of any output that must not be lost.

## Steps

### 1. Record the problem at final review

Open `/f/<nonce>`, check the video, and submit the problem decision with a
comment describing what is wrong. Do not approve the video if it needs
reprocessing.

The controller sets the talk to `remove`. The dispatcher then needs a removal
action for that state.

### 2. Configure the remove state action

The default `state_actions` does not include `remove`. Add it to the existing
hash:

```perl
$state_actions->{remove} =
    'sreview-upload <%== $talkid %> remove';
```

Add the key to the existing `state_actions` hash; do not replace the hash with
one containing only `remove`, or the dispatcher will lose its other actions.

### 3. Configure the removal actions

`remove_actions` uses the same two-dimensional command format as upload
actions. The default is an `echo` placeholder that removes nothing.

For a file served from a local web root:

```perl
$remove_actions = [
    [ 'rm', '-f', '/srv/video/<%== $relative_file %>' ],
];
```

For a remote web server:

```perl
$remove_actions = [
    [ 'ssh', 'webserver',
      'rm', '-f', '/srv/video/<%== $relative_file %>' ],
];
```

For S3 or a CDN, use the provider's deletion command or API. Removal actions
run without a shell; pass every argument separately.

### 4. Let the dispatcher run

The dispatcher starts the removal action, which sets progress to `done` and
leaves the state at `remove`. The dispatcher then advances:

```text
remove -> removing -> waiting_for_files
```

If `published_headers` and `eventurl_format` are configured, the dispatcher
polls the public URL while the talk is in `removing`. Without those settings,
the `removing` stage completes automatically.

## Verify

Check that the talk returned to `waiting_for_files`:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress, comments
   from talks where id = <talkid>;"
```

Check the published URL is gone:

```bash
curl -s -o /dev/null -w '%{http_code}\n' \
  https://video.example.org/event/room/date/talk.webm
```

A removed file should return a not-found status, not the video. If a CDN or
proxy still serves it, invalidate the cache or remove the object there.

### Check the dispatcher's removal poll

If `published_headers` and `eventurl_format` are configured, the dispatcher
polls the published URL while the talk is in `removing`. Check the expected
headers and the configured URL template:

```bash
sreview-config --get=published_headers
sreview-config --get=eventurl_format
```

While the talk is in `removing`, inspect the URL the dispatcher will request:

```bash
curl -sI https://video.example.org/event/room/date/talk.webm
```

`published_headers` describes the **available** state. In `removing`, the
dispatcher sets progress to `done` once the response no longer matches those
headers, then advances to `waiting_for_files` on the next loop.

Watch the talk and the dispatcher log:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress from talks where id = <talkid>;"
journalctl -u sreview-dispatch --since '10 minutes ago'
```

If the talk stays in `removing`, check that `eventurl_format` produces a
reachable URL, that `HEAD` requests work through the proxy or CDN, and that
the response now fails the configured header check.

Without `published_headers` and `eventurl_format`, the `removing` stage
completes automatically. Still verify the public URL separately with `curl`.

Check the output collection if the removal action deleted the file there as
well. The talk should have no published output.

## Roll back

If the video was unpublished by mistake, restore the output from backup or
re-transcode the talk, then publish it again. Do not assume `remove_actions`
left the output collection intact; it may have deleted the only copy.

## Notes

- The default `state_actions` has no `remove` entry; without one, the talk
  moves to `remove` but no removal action runs.
- The default `remove_actions` is an `echo` placeholder and removes nothing.
- `remove_actions` address the publishing destination, not just the output
  collection. A file copied to a web server or CDN must be removed there.
- `sreview-upload` currently does not check action exit status. Verify the
  destination and the talk state rather than assuming a failed removal
  succeeded.
- With `cleanup = output` or `all`, `sreview-upload remove` can also remove
  the output collection files. Check the cleanup reference before combining
  cleanup and unpublishing.
- Final review does not return the talk to `cutting` or `preview`; it goes
  through `remove` and `removing`. Re-run the normal review and publish flow
  after fixing the recording.
- Tested with a safe `remove_actions` that moved the output file aside,
  followed by the dispatcher advancing the talk back to
  `waiting_for_files`. The `published_headers` polling path was not exercised.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Final review](../reference/web-ui/final-review.md)
- [Upload and publishing](../reference/media-processing/upload.md)
- [Cleanup and removal](../reference/media-processing/cleanup.md)
- [State machine](../reference/state-machine.md)
- [Manage talk review states](manage-review-states.md)
- [Publish cut or injected files directly](publish-directly.md)
