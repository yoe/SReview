# Change audio normalization

**Goal:** control whether `sreview-cut` normalizes the main audio track.

**Audience:** system administrators.

## When to use this

Use this when the source audio is already normalized, when normalization
causes an unwanted change, or when you want to use a different normalizer.
Normalization runs during cutting and affects the preview and every later
output that uses the cut audio.

For the cut pipeline and configuration, see
[Cutting](../reference/media-processing/cutting.md).

## The keep_audio flag

When a talk's flags contain `keep_audio: true`, `sreview-cut` skips the entire
audio post-processing block. It does not extract or merge a chosen audio
channel, and it does not run the normalizer. The `normalizer` setting has no
effect for that talk; the cut keeps the original audio streams.

The flag is all-or-nothing. To skip only normalization, set `normalizer` to
`none`; channel extraction and merging still run. To skip both, set
`keep_audio`.

This is useful for preserving multiple language tracks or a prepared audio
mix. Clear the flag and re-cut the talk to resume channel selection and
normalization.

!!! note "Independent audio handling is planned"

    A planned setting would let extraction and normalization be enabled or
    disabled independently. Exact values and defaults are still to be decided.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/55)

## Prerequisites

- A working cut and preview pipeline.
- The talk's raw recordings available.
- Permission to edit `/etc/sreview/config.pm` and re-cut the talk.

## Steps

### 1. Check the current setting

```bash
sreview-config --get=normalizer
```

The default is `ffmpeg`. Valid values are `ffmpeg`, `bs1770gain`, and `none`.
`bs1770gain` requires that tool to be installed.

### 2. Set the normalizer

Edit `/etc/sreview/config.pm`:

```perl
$normalizer = 'none';
```

Use `ffmpeg` to normalize with ffmpeg's loudness filter, or `bs1770gain` to
use that tool. `none` skips normalization and keeps the cut audio as it is.

### 3. Re-cut the talk

Set the talk back to `cutting` through the overview and let the dispatcher run,
or run the command directly:

```bash
sudo -u sreview sreview-cut 1
```

Re-cutting replaces the talk's intermediate files. Review and transcode the
talk again before publishing.

## Verify

Inspect the cut log. With `ffmpeg` normalization, the log contains
`loudnorm` filter invocations. With `none`, it contains no loudness
normalization step; the cut still extracts and remixes the audio.

Listen to the preview and compare the level with the source. If the talk was
already published, re-transcode and republish it to pick up the new cut.

## Roll back

Restore the previous `normalizer` value and re-cut the talk. Normalization
settings are not stored per talk, so changing the global value affects the
next cut of every talk.

## Notes

- Normalization applies to the main audio track, after channel selection.
- The `keep_audio` flag overrides the `normalizer` setting; see above.
- `none` is useful when the source is already loudness-normalized or when the
  normalizer changes intentional dynamics.
- `bs1770gain` is an external tool; install it before selecting that value.
- Changing the cut audio changes review previews and published output. Re-cut,
  re-review, and re-transcode as needed.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Handle stereo versus separate audio streams](audio-streams.md)
- [Cutting](../reference/media-processing/cutting.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [`sreview-cut`](../reference/cli/sreview-cut.md)
- [Tutorial chapter 6: Cutting and previews](../tutorial/06-cutting-previews.md)
- [Manage talk review states](manage-review-states.md)
