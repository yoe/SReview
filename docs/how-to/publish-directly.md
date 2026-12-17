# Publish cut or injected files directly

**Goal:** publish the approved preview video without credits, embedded
metadata, or a second transcode.

**Audience:** system administrators and event organisers.

## When to use this

Use this when SReview is mainly an upload and review system, and the approved
preview is good enough to publish. This is the usual path for injected or
already-final videos, and it also works for a normal cut when credits and a
higher-quality output profile are not needed.

[`sreview-notranscode`](../reference/cli/sreview-notranscode.md) copies the
preview (`main.<preview_exten>`) to the output collection with stream copy.
Use [`sreview-transcode`](../reference/cli/sreview-transcode.md) instead when
you need credits, metadata templates, or configured output profiles.

!!! bug "The intended source is the cut's main.mkv"

    If `sreview-previews` transcoded the cut, publishing the preview can be
    lower quality than the cut source. The cut's `main.mkv` should be used
    instead.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/37)

## Prerequisites

- A working cut and preview pipeline, or a talk that was injected through
  `sreview-inject` or `/i/<nonce>`.
- The talk's preview file `main.<preview_exten>` in the intermediate
  collection.
- `preview_exten` set to the actual extension of that preview.
- Permission to edit `/etc/sreview/config.pm` and run the media commands.

## Steps

### 1. Confirm the preview file and extension

Check the configured preview extension:

```bash
sreview-config --get=preview_exten
```

`preview_exten` does not select the preview codec. It tells `sreview-web`
and `sreview-notranscode` which preview extension to expect. The actual codec
is chosen by `sreview-previews`, which may copy an already-compatible cut
instead of re-encoding it. The configured default is `webm`, but in the
tested h264/AAC recording, `sreview-previews` produced `main.mp4`.

Locate the talk's intermediate files, or run the preview step again:

```bash
sudo -u sreview sreview-previews 1
```

For a direct intermediate collection, the preview is below the talk's
nonce-based path:

```bash
file /srv/sreview/web/public/<nonce-path>/0/main.mp4
```

The no-transcode path requires this preview. If only `main.mkv` exists, run
`sreview-previews` first.

### 2. Set the preview extension

Set `preview_exten` to the extension of the file that actually exists:

```perl
$preview_exten = 'mp4';
```

Use `webm` instead when the preview is `main.webm`. This setting does not
change the preview codec; it declares the expected filename to
`sreview-web` and `sreview-notranscode`. It also becomes the published output
extension.

### 3. Point the transcoding state at sreview-notranscode

Edit `/etc/sreview/config.pm`:

```perl
$state_actions->{transcoding} =
    'sreview-notranscode <%== $talkid %>';
```

The dispatcher runs this command when the talk enters `transcoding`. The
command sets progress to `done`; it does not change the talk state, so the
normal state flow continues to upload.

For a one-off test, stop `sreview-dispatch` first so it does not also start
the normal `sreview-transcode` action, leave the state action unchanged, and
run the command directly. Start the dispatcher again afterward.

### 4. Publish the talk

Run the command directly:

```bash
sudo -u sreview sreview-notranscode 1
```

Or let the dispatcher process the talk through its normal state flow. The
output is written as:

```text
<outputdir>/<output subdirectories>/<slug>.<preview_exten>
```

With the default `output_subdirs`, the tested output was:

```text
/srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.mp4
```

## Verify

Check that the output exists and has the same media properties as the
preview:

```bash
ffprobe -v error -show_entries format=duration:stream=codec_name,codec_type \
  -of default=nw=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.mp4
```

In the tested run, the preview and output were both h264/AAC, the durations
were 20.1155 and 20.1162 seconds, and the file sizes differed by only a few
bytes. No opening or closing credits were added.

Check the talk's progress:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress from talks where id = 1;"
```

Progress should be `done`. The state remains `transcoding` until the
dispatcher advances it.

## Roll back

Restore the normal transcoding action and re-transcode the talk:

```perl
$state_actions->{transcoding} =
    'sreview-transcode <%== $talkid %>';
```

```bash
sudo systemctl restart sreview-dispatch
```

Set the talk back to `transcoding` through the overview and let the
dispatcher run, or run `sreview-transcode` directly. The output file is
overwritten for each configured profile. If the extension changes, remove
the old no-transcode output after the new files have been verified.

Do not delete the preview or cut files; they are the input for the normal
transcode path.

## Notes

- This path publishes the preview, not the cut's `main.mkv`. The preview must
  already exist.
- It performs stream copy only. It does not add credits, metadata, or the
  configured `output_profiles`.
- The output extension is `preview_exten`, not the extension of an output
  profile. Only one output file is produced per talk.
- The output layout still follows `outputdir` and `output_subdirs`.
- For injected videos, make sure the injection has produced a preview before
  the talk reaches `transcoding`, or run `sreview-previews` first.
- A mismatch between `preview_exten` and the actual preview filename makes
  the command fail with a missing-input error. Check the file before changing
  the setting.
- `sreview-notranscode` sets progress to `done`; the dispatcher still performs
  the state transition.
- The tested run published a normal cut preview. The injected-video workflow
  uses the same command after injection and preview generation, but it was not
  exercised in this recipe.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Inject an existing prerecording](inject-prerecording.md)
- [No-transcode output](../reference/media-processing/notranscode.md)
- [Injection](../reference/media-processing/injection.md)
- [Previews](../reference/media-processing/previews.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [`sreview-notranscode`](../reference/cli/sreview-notranscode.md)
- [`sreview-inject`](../reference/cli/sreview-inject.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
