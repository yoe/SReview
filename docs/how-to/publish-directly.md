# Publish cut or injected files directly

**Goal:** publish the approved cut video without credits, embedded metadata,
or a second transcode.

**Audience:** system administrators and event organisers.

## When to use this

Use this when SReview is mainly an upload and review system, and the cut's
`main.mkv` is good enough to publish. This is the usual path for injected or
already-final videos, and it also works for a normal cut when credits and a
higher-quality output profile are not needed.

[`sreview-notranscode`](../reference/cli/sreview-notranscode.md) stream-copies
the cut's `main.mkv` to the output collection. Use
[`sreview-transcode`](../reference/cli/sreview-transcode.md) instead when you
need credits, metadata templates, or configured output profiles.

!!! bug "The no-transcode path copies the preview"

    `sreview-notranscode` currently reads `main.<preview_exten>` instead of
    the cut's `main.mkv`. If `sreview-previews` had to transcode the cut to
    the low-quality preview profile, the published file is lower quality than
    the cut source.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/37)

## Prerequisites

- A working cut, or a talk that was injected through `sreview-inject` or
  `/i/<nonce>`.
- The talk's `main.mkv` in the intermediate collection.
- `preview_exten` set to a container that supports the cut's codecs.
- Permission to edit `/etc/sreview/config.pm` and run the media commands.

## Steps

### 1. Confirm the cut file

Check the configured output container:

```bash
sreview-config --get=preview_exten
```

Locate the talk's cut output or injection output. For a direct intermediate
collection, it is below the talk's nonce-based path:

```bash
file /srv/sreview/web/public/<nonce-path>/0/main.mkv
```

Check the cut's codecs:

```bash
ffprobe -v error \
  -show_entries stream=codec_type,codec_name \
  -of default=nw=1 \
  /srv/sreview/web/public/<nonce-path>/0/main.mkv
```

The no-transcode path requires this file. It does not use the preview as a
fallback.

### 2. Set the output container

`preview_exten` selects the output container. It must be compatible with the
cut's codecs:

- h264 video with AAC audio: use `mp4`;
- VP8 or VP9 video with Vorbis or Opus audio: use `webm`.

For example, for an h264/AAC cut:

```perl
$preview_exten = 'mp4';
```

This setting also controls the preview filenames produced by
[`sreview-previews`](../reference/cli/sreview-previews.md). It does not re-encode the
cut. If the codecs are not valid for the selected container, the command
fails instead of publishing an unplayable file.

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

With the default `output_subdirs`, an h264/AAC cut published as MP4 is:

```text
/srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.mp4
```

## Verify

Check that the output exists and has the same codecs and duration as the
cut's `main.mkv`:

```bash
ffprobe -v error -show_entries format=duration:stream=codec_name,codec_type \
  -of default=nw=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.mp4
```

No opening or closing credits are added. Check the talk's progress:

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

Do not delete the cut files; they are the input for the normal transcode
path.

## Notes

- This path publishes the cut's `main.mkv`. The file must already exist; the
  preview is not used as a fallback.
- It performs stream copy only. It does not add credits, metadata, or the
  configured `output_profiles`.
- The output extension is `preview_exten`, not the extension of an output
  profile. Only one output file is produced per talk.
- The output layout still follows `outputdir` and `output_subdirs`.
- For injected videos, `sreview-inject` creates `main.mkv`; a separate
  preview step is not required before transcoding.
- If the cut's codecs do not fit `preview_exten`, the command fails. Choose a
  compatible container or use `sreview-transcode`.
- `sreview-notranscode` sets progress to `done`; the dispatcher still performs
  the state transition.

## Related

- [Inject an existing prerecording](inject-prerecording.md)
- [No-transcode output](../reference/media-processing/notranscode.md)
- [Injection](../reference/media-processing/injection.md)
- [Previews](../reference/media-processing/previews.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [`sreview-notranscode`](../reference/cli/sreview-notranscode.md)
- [`sreview-inject`](../reference/cli/sreview-inject.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
