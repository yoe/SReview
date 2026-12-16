# 8. Transcoding and publishing

**Goal:** understand how an approved preview becomes the final output file,
inspect that file and its metadata, and learn which publishing steps a
production deployment adds after the transcode.

Chapter 7 approved **A quickstart talk** and the dispatcher transcoded it to
`done`. The workshop talk is still in `preview`; the second talk is still
incomplete. This chapter inspects the output from the quickstart talk. The
lab stops after the transcode, so the upload and publishing steps are
explained but not exercised here.

## 1. From preview to production

When a reviewer approves a talk, the talk stays in `preview` with progress
`done`. On its next loop, the dispatcher advances it to `transcoding` and
runs the matching action from `state_actions`:

```text
sreview-transcode <talkid>
```

The lab redirects the output of that command to
`script-output/trans.<talkid>.out` and `.err`. These log files are
replaced each time the same talk is transcoded, so they always describe
the latest run.

`sreview-transcode` does the following:

1. Reads the talk and the path of its approved cut.
2. Renders the opening and closing credit templates to images.
3. Converts those images, and an apology image if the talk has one, into
   short video clips that match the main video. SVG templates produce
   five-second clips; Synfig templates use their animation length.
4. Concatenates the opening credits, the apology slide (if any), the main
   cut, and the closing credits.
5. Encodes the result once for every configured output profile, adding
   metadata and using multi-pass encoding where the profile enables it.
6. Writes the final files to the output collection and marks the talk's
   progress `done`.

The dispatcher then advances the talk to the next state. In the lab, every
stage after `transcoding` is configured as `sreview-skip`, so the talk
reaches `done` as soon as the transcode finishes. A production deployment
runs some of them; section 7 explains the difference.

## 2. Find the output file

The output collection is the `outputdir` directory. Under it, SReview
creates one directory per value in `output_subdirs`, followed by the talk
slug and the profile extension. The default subdirectories are the event,
room, and date.

List the lab's output:

```bash
find docs/examples/quickstart/quickstart-lab/output -type f | sort
```

Expected:

```text
docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm
docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm-multipass-0.log
```

The first file is the final video. The second is the log from the first
pass of the two-pass encode; it is a working file, not part of the
published result.

With the default `output_profiles` of `["webm"]`, SReview produces one
file with the `.webm` extension. Each additional output profile adds another
file with that profile's extension. The
[`sreview-transcode` reference](../reference/cli/sreview-transcode.md) lists
the possible `output_subdirs` fields.

## 3. Inspect the video

Use `ffprobe` to read the container and stream properties:

```bash
OUT=docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm
ffprobe -v error \
  -show_entries format=duration,size,bit_rate \
  -show_entries stream=codec_name,codec_type,channels,sample_rate,width,height \
  -of default=nw=1 "$OUT"
```

Expected output includes the following; the size and bitrate depend
slightly on the ffmpeg version:

```text
codec_name=vp9
codec_type=video
width=320
height=240
codec_name=opus
codec_type=audio
sample_rate=48000
channels=1
duration=70.040000
size=2424140
bit_rate=276886
```

The video is VP9 and the audio is Opus in a WebM container. The source
recording is 320x240, and the output keeps those dimensions. The default
`webm` profile produces a web-oriented file; in this lab it is about
2.4 MB.

The duration is about seventy seconds: five seconds of opening credits,
the approximately sixty-second talk, and five seconds of closing credits.
The cut's main fragment is 60.011 seconds; the extra fraction comes from
the source timestamps and the muxer.

To check that the file decodes without errors:

```bash
ffmpeg -v error -i "$OUT" -f null -
```

This prints nothing when the file is valid.

## 4. What the metadata says

SReview adds metadata tags from the `metadata_templates` configuration.
Show the tags in the container:

```bash
ffprobe -v error -show_entries format_tags -of default=nw=1 "$OUT"
```

Expected output includes:

```text
TAG:title=A quickstart talk
TAG:RECORDING_LOCATION=main
TAG:SPEAKERS=Sammy Speaker
TAG:SYNOPSIS=A short synthetic talk for the SReview quickstart.
TAG:DATE=2026-06-01
TAG:EVENT=testevent
TAG:ENCODER=Lavc63.24.100 libvpx-vp9
```

`ffprobe` may show some tag names in upper case even when the configured
name is lower case. `ENCODER` is added by ffmpeg, not by SReview, and its
exact value depends on the ffmpeg version.

The default `metadata_templates` can set these tags:

| Tag | Default value |
|---|---|
| `title` | the talk title |
| `event` | the configured event name |
| `speakers` | the speaker list |
| `track` | the track name |
| `date` | the talk date |
| `recording_location` | the room name |
| `synopsis` | the talk description |
| `subtitle` | the talk subtitle |
| `license` | the `video_license` configuration value |
| `url` | the talk's event URL |

Each template is evaluated with the talk in `$talk` and the configuration
in `$config`. A tag is omitted when its rendered value is empty. The lab
talk has no track or subtitle, has no `video_license`, and has no
`eventurl_format`, so those four tags do not appear. Setting
`video_license` adds a license tag when the container supports it.

The `/released` endpoint uses the same talk metadata and the
`output_subdirs` layout:

```bash
curl -s http://127.0.0.1:3000/released
```

The `videos` entry for **A quickstart talk** includes its title, speakers,
description, times, room, upstream ID, and the relative video path
`testevent/main/2026-06-01/quickstart-talk.webm`.

## 5. Credits, apology, and templates

The opening and closing slides come from `preroll_template` and
`postroll_template`. The lab sets both to
`docs/examples/quickstart/title.svg`. That template uses the SVG placeholders
`@TITLE@`, `@SPEAKERS@`, and `@DATE@`; SVG templates also support `@ROOM@`,
`@SUBTITLE@`, and `@APOLOGY@`, and SReview XML-escapes their values before
substitution. The placeholders are SVG-only. Both SVG and Synfig templates
are processed by Mojo::Template with the talk in `$talk`, so they can use the
talk object directly.

The lab's `title.svg` is 320x240, the same nominal size as the video.
Templates should have the same nominal dimensions as the video, because
the generated slide is concatenated with the main video rather than scaled
to fit.

Each SVG slide becomes a five-second clip; a Synfig slide uses its animation
length. If `input_profile` is set, SReview uses that profile to generate slide
clips with properties that can be concatenated with the main video. If it is
unset, as in the lab, the main input video is used as the reference.

`template_format` selects `svg` or `synfig` for all templates. You cannot
mix the two formats in one installation. If no `postroll_template` is set,
you can provide a static PNG through `postroll`; that PNG is also shown for
five seconds. For the SVG setup steps and verification, see
[Configure opening and closing credits](../how-to/opening-closing-credits.md).

An apology slide is inserted after the opening credits when the talk has a
non-empty `apologynote` and `apology_template` is configured. The template
is required as soon as any talk has an apology note. The lab has neither an
apology note nor an `apology_template`, so the apology path is not
exercised here. See [Add an apology slide](../how-to/apology-slide.md) for a
tested configuration.

## 6. Profiles and multi-pass encoding

`output_profiles` names the encodings to produce. The default is `webm`.
`extra_profiles` defines additional profiles by inheriting from an existing
profile and overriding settings. `input_profile` describes the properties
the slide clips must have; it is not an output profile.

For a tested custom profile example, see
[Use a custom output profile](../how-to/custom-output-profile.md).

`video_multi_profiles` decides which profiles use multi-pass encoding.
Profiles not listed there default to multi-pass enabled. The default table
disables it for `av1` (which does not support it in the current tooling)
and for `copy` (where it would be meaningless).

The lab's `webm` profile uses two passes. The transcode log contains both
ffmpeg invocations:

```bash
grep -o "'-pass' '[12]'" \
  docs/examples/quickstart/quickstart-lab/script-output/trans.1.out
```

Expected:

```text
'-pass' '1'
'-pass' '2'
```

The first pass measures the content and writes the multipass log. The
second pass uses those measurements to distribute the bitrate. This is why
`quickstart-talk.webm-multipass-0.log` sits next to the output file. It is in
the collection because the lab uses the `direct` access method; with other
access methods SReview does not create a file object for the log, so it is
not stored in the collection.

## 7. Publishing in a real deployment

The lab's `state_actions` send `fixuping`, `uploading`, `publishing`,
`notify_final`, `finalreview`, `announcing`, `transcribing`, and `syncing`
to `sreview-skip`. The output exists in the output collection, but the lab
does not copy it to a web server, wait for it to become visible, or notify
anyone.

A production instance can continue through this chain:

```text
transcoding -> fixuping -> uploading -> publishing
            -> notify_final -> finalreview -> announcing
            -> transcribing -> syncing -> done
```

Only the stages you configure run. Apart from `publishing`, a state with no
action in `state_actions` waits until it is configured or an administrator
changes it. `fixuping` is an optional custom post-processing state; the lab
skips it. `publishing` is special: the dispatcher handles it directly, so
you do not normally add a `state_actions` entry for it.

### Upload actions

The default `uploading` action is `sreview-skip`, not `sreview-upload`. To
publish files, configure `uploading` to run `sreview-upload <talkid>` and
set `upload_actions` to the command that copies each output file to its
destination. `upload_actions` is an array of command arrays. Each component
is rendered as a Mojo::Template with:

- `$file`: the path to the output file;
- `$relative_file`: the file's path inside the output collection, including
  the `output_subdirs` components;
- `$base`: the output collection's base path;
- `$talk`: the talk object.

Commands run without a shell. The default `upload_actions` value is only an
`echo` placeholder; it does not copy anything. The
[`sreview-upload` reference](../reference/cli/sreview-upload.md) has a
complete `rsync -R` example that preserves the event, room, and date path
on the destination.

`sreview-upload` can also run in `sync` mode, using `sync_actions` and
`sync_extensions`, and in `remove` mode, using `remove_actions`, for
unpublishing. The state machine reference covers those transitions.

### Published headers

After the upload, the dispatcher can wait until the published file is
actually visible. It does this in the `publishing` and `removing` states by
sending a HEAD request to the talk's event URL and comparing the response
with `published_headers`.

Both `eventurl_format` and `published_headers` must be set for this check:

- `eventurl_format` generates the public URL for the talk;
- `published_headers` lists the status code or headers that mean
  "published". Use the special `_code` key for the HTTP status code.

If either setting is missing, the dispatcher marks the progress of
`publishing` and `removing` as `done` immediately, so the talk advances
without waiting. That lets a simple installation continue, but it does not
prove that the file is reachable. Set both when publishing to a web server
or content delivery network.

### Cleanup

`cleanup` controls which working files are removed after `sreview-upload`
has run its actions:

- `none` (the default) keeps everything;
- `previews`, in upload mode, removes the cut and preview intermediates
  from the intermediate collection;
- `output` removes the transcoded output files and, with the `direct`
  access method, their multipass logs;
- `all` removes both sets.

Cleanup only happens through `sreview-upload`. If the state uses
`sreview-skip`, nothing is removed. Choose `output` only after the upload
action has copied or transferred the file somewhere else.

## 8. The no-transcode path

`sreview-notranscode` is an alternative to `sreview-transcode`. It
stream-copies the cut's `main.mkv` to the output collection. It does not add
credits or metadata, and it does not encode the configured output profiles.
`preview_exten` selects the output container, which must be compatible with
the cut's codecs.

!!! bug "The no-transcode path copies the preview"

    `sreview-notranscode` currently reads `main.<preview_exten>` instead of
    the cut's `main.mkv`. If `sreview-previews` had to transcode the cut to
    the low-quality preview profile, the published file is lower quality than
    the cut source.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/37)

Use it when SReview is mainly an upload and review system for injected
videos, and when credits and a high-quality transcode are not needed.
Configure the `transcoding` state action to call `sreview-notranscode`
instead of `sreview-transcode`. The
[`sreview-notranscode` reference](../reference/cli/sreview-notranscode.md)
covers its configuration. For the setup and verification, see
[Publish cut or injected files directly](../how-to/publish-directly.md).

The lab does not use this path; its quickstart talk was transcoded to VP9
and Opus.

## Exercise

1. Confirm that **A quickstart talk** is in state `done`.
2. List the output collection and identify the video and the multipass log.
   The log is present because the lab uses the `direct` access method.
3. Probe the video: confirm VP9 video, Opus audio, 320x240, and a duration
   of about seventy seconds.
4. Decode the file with `ffmpeg -f null -` and confirm that it reports no
   errors.
5. List the metadata tags and map each tag to a row in the
   `metadata_templates` table.
6. Explain why `track`, `subtitle`, `license`, and `url` are absent from
   this talk's metadata.
7. Explain why the lab reaches `done` without uploading or publishing, and
   which configuration changes a production deployment would need.

## Checkpoint

You should be able to show:

- the quickstart talk in state `done`;
- a playable `quickstart-talk.webm` in the output collection;
- VP9 video and Opus audio at 320x240;
- a duration of about seventy seconds, including two five-second slides;
- title, event, speakers, synopsis, date, and recording-location tags;
- a two-pass multipass log next to the output, with `direct` access;
- an explanation of the upload, published-header, and cleanup stages that
  the lab skips;
- an explanation of when `sreview-notranscode` is appropriate.

## If it went wrong

### The output file is missing

Check the talk state first. If it is still `transcoding`, the transcode may
still be running or may have failed. Inspect
`docs/examples/quickstart/quickstart-lab/script-output/trans.1.err` and
`trans.1.out`. Chapter 10 covers recovering a talk that is stuck in a
running state.

### The output has the wrong duration

Compare the duration of the cut's `main.mkv` with the output. The output is
the approved cut plus two five-second slides. If the cut itself is wrong,
review the approval and correction serial in chapter 7, request a new
review round, and run the dispatcher again.

### The metadata is missing or incomplete

Check the talk fields used by `metadata_templates`. Empty values are
omitted, so a missing track, subtitle, license, or event URL is expected
when those values are not configured. For a license tag, set
`video_license`.

### The output is not available on the web

This is expected in the lab. The output collection is not the web root.
A production deployment configures `upload_actions` to copy the file and
`published_headers` with `eventurl_format` to wait for it to appear.

### `ffprobe` is not installed

Run it inside the worker container instead:

```bash
docker compose exec worker ffprobe -v error \
  -show_entries format=duration \
  -of default=nw=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.webm
```

### The transcode failed

The log is in `trans.1.err`. Possible causes include an unreadable or
invalid cut file, a missing credit template, a template with the wrong
dimensions, or a missing `apology_template` when a talk has an apology
note. Fix the cause and run the dispatcher again after resetting the
talk's progress; chapter 10 describes the safe recovery steps.

## What you learned

- Approval moves a talk to `transcoding`; the dispatcher runs
  `sreview-transcode`.
- Transcoding adds five-second opening and closing slides, concatenates
  them with the cut, and encodes one file per output profile.
- `output_subdirs` and the talk slug determine the output path, and
  multi-pass encoding leaves a multipass log beside the file when the output
  collection uses the `direct` access method.
- `metadata_templates` sets container tags; empty values are omitted, and
  `video_license` supplies the license tag.
- SVG and Synfig templates, and the optional apology slide, should match
  the video dimensions.
- The lab skips upload, publishing, cleanup, notifications, and final
  review. A production deployment configures those stages explicitly.
- `published_headers` and `eventurl_format` make the `publishing` state wait
  for the file to become visible; otherwise it completes immediately.
- `sreview-notranscode` copies the cut's `main.mkv` without credits or a
  transcode.

## Next

The next chapter covers administration: the dashboard, users and
volunteers, events, rooms, tracks, speakers, talks, corrections, final
review, and the released metadata page. Keep the lab, the quickstart
output, and the remaining preview and incomplete talks.

For the exhaustive option list, see the
[configuration reference](../reference/configuration/all-options.md) and
the [`sreview-transcode`](../reference/cli/sreview-transcode.md),
[`sreview-upload`](../reference/cli/sreview-upload.md), and
[`sreview-notranscode`](../reference/cli/sreview-notranscode.md) references.
