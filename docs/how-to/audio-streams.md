# Handle stereo versus separate audio streams

**Goal:** tell `sreview-cut` how the primary and backup audio are stored in the
raw recording.

**Audience:** system administrators.

## When to use this

Use this when recordings carry a primary and a backup audio source. Recording
systems store them in different ways:

- one stereo stream with the primary source in the left channel and the backup
  in the right channel;
- two separate mono streams, one for the primary and one for the backup;
- a single ordinary stereo stream with no backup source.

Set `audio_multiplex_mode` to match the recording system. The wrong value can
make the backup source disappear, treat ordinary stereo as two alternates, or
make the extracted audio sound wrong.

SReview expects a single **mono** source for the chosen channel and selects
the loudness normalization algorithm intended for a mono signal. In `stream`
mode, the two input streams should be mono. If a stream is stereo, SReview
still normalizes both channels, but it uses the mono algorithm. That is not the
optimal algorithm for stereo and may not produce the best result. This does
not normally make the cut fail.

The mono/stereo normalization caveat applies only when normalization runs.
With `$normalizer = 'none'`, `sreview-cut` still extracts and merges the
selected channel, but skips normalization. To disable the entire extraction,
merging, and normalization block, set the talk's `keep_audio` flag. The flag
is all-or-nothing.

!!! note "Independent audio handling is planned"

    A planned setting would let extraction and normalization be enabled or
    disabled independently. Exact values and defaults are still to be decided.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/55)

## Prerequisites

- A working cut and preview pipeline.
- The raw recording available for inspection.
- `ffprobe` on the host that runs the cut.
- Permission to edit `/etc/sreview/config.pm` and re-cut the talk.

## Steps

### 1. Inspect the raw audio layout

```bash
ffprobe -v error \
  -show_entries stream=index,codec_type,codec_name,channels,channel_layout \
  -of default=nw=1 /srv/sreview/incoming/main/2026-06-01/13:00:00.mp4
```

Typical results:

| Result | Mode |
|---|---|
| One audio stream, `channels=2`, `channel_layout=stereo`, left/right are primary/backup | `stereo` |
| Two audio streams, each `channels=1`, `channel_layout=mono` | `stream` |
| One ordinary stereo stream with no backup source | `none` |

If the recording has two stereo streams, `stream` mode is not the intended
layout. The two sources should be mono. Downmix each stream before cutting if
you need the normalization to behave as expected.

### 2. Set the mode

Edit `/etc/sreview/config.pm`:

```perl
$audio_multiplex_mode = 'stream';
```

Values:

- `stereo` (default): primary in the left channel, backup in the right channel
  of the first audio stream.
- `stream`: primary in the first audio stream, backup in the second. Both
  streams should be mono.
- `none`: one audio stream with no backup source. A stereo right channel is
  not treated as backup audio.

### 3. Re-cut the talk

Set the talk back to `cutting` through the overview, or run the command
directly:

```bash
sudo -u sreview sreview-cut 1
```

The cut extracts the selected audio channel, merges it with the video, and
then runs the configured normalizer. The reviewer can choose a different
source during review; that choice is stored as the `audio_channel`
correction.

## Verify

Inspect the cut log for the audio extraction commands.

For `stream` mode, the log selects the two mono streams separately:

```text
-map 0:a:0   # primary
-map 0:a:1   # backup
```

The combined sample uses both:

```text
[0:1][0:2]amix=inputs=2:duration=first
```

For `stereo` mode, the log contains channel mapping such as `FL-0` and `FR-0`.

The intermediate collection should contain three sample sets:

```text
audio0.wav  audio1.wav  audio2.wav
audio0.mp3  audio1.mp3  audio2.mp3
audio0.ogg  audio1.ogg  audio2.ogg
```

Listen to the samples during review. The selected source should be clear and
at a normal level; a missing or doubled source usually means the mode is
wrong.

In the tested two-mono-stream run, the cut log used `-map 0:a:0` and
`-map 0:a:1`, the combined sample used `amix`, and the final `main.mkv`
contained one mono AAC stream.

If normalization sounds wrong, check that the input sources are mono and
review [Change audio normalization](audio-normalization.md).

## Roll back

Restore the previous `audio_multiplex_mode` value and re-cut the talk. The
mode is global, so the change affects the next cut of every talk. Review and
transcode the talk again after re-cutting.

## Notes

- SReview selects the mono loudness-normalization algorithm. For `stream`,
  use two mono streams rather than one stereo stream. A stereo source may
  still cut, and both channels are still normalized, but the mono algorithm is
  not the optimal one for stereo, so the result may not be as good.
- `stereo` splits the left and right channels. Do not use it for ordinary
  stereo that has no backup source; use `none`.
- `none` does not make a stereo stream mono. It tells SReview that the right
  channel is not a backup source.
- The `keep_audio` talk flag bypasses channel extraction, merging, and
  normalization entirely. See
  [Change audio normalization](audio-normalization.md#the-keep_audio-flag).
- With `$normalizer = 'none'`, channel extraction still runs; only
  normalization is skipped. The mono/stereo caveat applies when normalization
  is actually enabled.
- The `audio_channel` correction selects which extracted source is used in the
  final cut. It does not change how the raw recording is multiplexed.
- The `stream` test used a synthetic recording with two mono AAC streams.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Cutting and audio configuration](../reference/configuration/cutting-and-audio.md)
- [Cutting](../reference/media-processing/cutting.md)
- [Change audio normalization](audio-normalization.md)
- [`sreview-cut`](../reference/cli/sreview-cut.md)
- [Manage talk review states](manage-review-states.md)
- [Tutorial chapter 6: Cutting and previews](../tutorial/06-cutting-previews.md)
