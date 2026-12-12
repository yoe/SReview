# Inject an existing prerecording

**Goal:** replace a talk's source recording with an already-edited media file.

**Audience:** system administrators and event organisers.

## When to use this

Use this when the original recording is missing or unusable, or when someone
can supply a corrected file that the review interface cannot produce. The
injected file becomes the talk's `main.mkv`, and the normal preview, review,
and publishing pipeline continues from there.

Injection bypasses detection and cutting. It is destructive for that talk:
`sreview-inject` deletes the talk's existing intermediate directory before
writing the new file.

There are two entry points:

- the `/i/<nonce>` web upload for a speaker or reviewer;
- the `sreview-inject` command for an administrator.

This recipe uses the command-line path. For the web hand-off, including
`can_inject` and `inject_fatal_checks`, see
[Injection](../reference/media-processing/injection.md) and
[tutorial chapter 9](../tutorial/09-administration.md#6-injecting-a-recording).

## Prerequisites

- A scheduled talk in the database.
- The replacement media file readable by the `sreview` user.
- A working dispatcher, preview, and publishing pipeline.
- Permission to run `sreview-inject` as `sreview`.
- `input_profile` configured if the input may need transcoding. The default
  skip-check set is empty, so the input is normally stream-copied.

## Steps

### 1. Select the talk and file

The talk can be selected by numeric ID, nonce, or slug:

```bash
sreview-inject -i /srv/sreview/incoming/replacement.mp4 -t 42
sreview-inject -i /srv/sreview/incoming/replacement.mp4 -n <nonce>
sreview-inject -i /srv/sreview/incoming/replacement.mp4 -s talk-slug
```

Use exactly one of `-t`, `-n`, or `-s`. The command overrides the current
talk state and sets it to `injecting`.

### 2. Decide whether to copy or transcode

With the default empty `inject_transcode_skip_checks`, the input audio and
video streams are copied without re-encoding. Configure checks when the input
must meet specific properties:

```perl
$inject_transcode_skip_checks = {
    video_width => { min => 1280, max => 1920 },
    video_codec => { val => 'h264' },
    audio_codec => { val => 'aac' },
};
```

If every check passes, the streams are copied. If any check fails, the input
is transcoded using `input_profile`; configure that profile when a check can
fail. `extra_profiles` supplies custom profile definitions.

The `--audionormal` option requests audio normalization, but only on the
transcode path. On the copy path it has no effect.

### 3. Run the injection

```bash
sudo -u sreview sreview-inject \
  -i /srv/sreview/incoming/replacement.mp4 \
  -s talk-slug
```

The command writes:

```text
<pubdir>/<relative_name>/main.mkv
```

`relative_name` is derived from the talk nonce and correction serial. The
existing intermediate directory for that talk is removed first.

### 4. Let the dispatcher continue

After the injection, the dispatcher advances the talk to
`generating_previews`, where the normal preview and review pipeline takes
over. If the dispatcher is not running, start it or run the preview command
manually after the talk is in the correct state.

## Verify

Check the talk and its injected flag:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, slug, state, progress, flags, active_stream
   from talks where slug = 'talk-slug';"
```

A successful direct injection leaves the talk in `injecting` with progress
`done` and sets `is_injected` in the flags. The dispatcher then moves it on.

Check the stored file and its media properties:

```bash
nonce=$(sudo -u postgres psql -d sreview -Atc \
  "select nonce from talks where slug = 'talk-slug';")
ffprobe -v error -show_entries format=duration:stream=codec_name,codec_type \
  -of default=nw=1 \
  "/srv/sreview/web/public/${nonce:0:1}/${nonce:1:2}/${nonce:3}/0/main.mkv"
```

The file should be `main.mkv`, with the expected codecs and duration. Then
open the review page and confirm that the preview is generated from the
injected file. Injected talks default to the `confirm` review template unless
`review_template` overrides it.

## Roll back

There is no automatic undo for injection. To restore a camera recording:

1. remove the `is_injected` flag and the injected `main.mkv`;
2. restore or re-detect the original raw recording;
3. re-cut the talk.

`sreview-cut` refuses to re-cut a talk whose `is_injected` flag is set. It
sets progress to `failed` and records the comment
`tried to re-cut an injected talk`. Clear the flag before re-cutting.

If you still have the previous injected or cut file, keep it until the
replacement has been reviewed.

## Notes

- Injection removes the talk's existing intermediate directory. Do not run it
  on a talk whose cut or previews you still need without a backup.
- The default empty skip-check set copies the input streams. Configure
  `inject_transcode_skip_checks` and `input_profile` if you need validation
  or re-encoding.
- `--audionormal` only applies when the transcode path is selected. On the
  copy path it is ignored.
- The web upload path uses `sreview-inject-job` instead of a direct
  `sreview-inject` call; see the [injection reference](../reference/media-processing/injection.md).
- Injected talks are marked with `is_injected`, which affects later stages
  such as `sync-states`.
- The tested run used a direct CLI injection with the default copy path. The
  web-upload path was not exercised.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Injection](../reference/media-processing/injection.md)
- [`sreview-inject`](../reference/cli/sreview-inject.md)
- [`sreview-inject-job`](../reference/cli/sreview-inject-job.md)
- [Previews](../reference/media-processing/previews.md)
- [Publish cut or injected files directly](publish-directly.md)
- [Tutorial chapter 9: Administration](../tutorial/09-administration.md#6-injecting-a-recording)
