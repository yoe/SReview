# Cutting and audio configuration

**Audience:** administrators who configure `sreview-cut`.

Cutting uses the raw recordings, the talk's corrections, and a set of audio
and encoder options. The command is described in
[cutting](../media-processing/cutting.md).

## Audio multiplex mode

`audio_multiplex_mode` describes how the primary and backup audio are stored
in the raw files:

| Value | Meaning |
|---|---|
| `stereo` (default) | Primary audio in the left channel of the first stream, backup in the right channel. |
| `stream` | Primary audio in the first stream, backup in the second stream. |
| `none` | Only one audio stream; a stereo right channel is not backup audio. |

Set this to match the recording system. If it is wrong, the backup channel
may be missing or a normal stereo track may be treated as two channels. For
the setup and verification, see
[Handle stereo versus separate audio streams](../../how-to/audio-streams.md).

The reviewer chooses one of the available audio channels during review; the
choice is stored as the `audio_channel` correction.

## Audio normalization

Audio normalization aims to make recordings play back at approximately the
same loudness. It is a complex subject; the relevant measure here is average
loudness, not peak level. The implementation in SReview follows the relevant
broadcasting-industry standards, so the result should have the loudness
expected for TV playback.

```perl
$normalizer = 'ffmpeg';
```

Values:

- `ffmpeg`: use ffmpeg loudness normalization;
- `bs1770gain`: use bs1770gain;
- `none`: disable normalization.

Normalization runs on the main cut unless the talk's `keep_audio` flag is
set. If the normalizer fails, `sreview-cut` logs `normalization failed,
skipping...` and continues with the unnormalized audio.

The reviewer can still hear the result and request a new cut if it is wrong.

## Input profile

```perl
$input_profile = 'webm';
```

AccurateCut sometimes re-encodes a fragment. `input_profile` supplies the
encoder settings for that re-encode and must match the raw recording's
encoder.

If unset, the raw input file is used as the reference. That works for some
codecs, such as VP9, but Media::Convert cannot reliably detect all encoder
options for others, such as H.264/MP4. Set it explicitly when in doubt.

`extra_profiles` supplies custom profile definitions when resolving
`input_profile`.

## Canonical duration

Optional duration passed while probing input assets, in the form accepted by
Media::Convert. Use it when probing would otherwise produce an unstable or
incorrect duration.

## Cut fixups

```perl
$cut_fixups = [
    ['/usr/local/bin/fix-audio', '--normalize'],
];
```

Each entry is an array of a command and its arguments. After the main cut is
written, the main video filename is appended as the final argument and the
command is run without a shell.

A fixup command that exits non-zero aborts the cut with:

```text
fixup command failed
```

Use fixups for checks or transformations that must happen immediately after
the cut, before previews and transcoding. For a task-oriented setup, see
[Apply a custom cut fixup](../../how-to/cut-fixups.md).

## keep_audio

`keep_audio` is a talk flag, not a global option. When set, `sreview-cut`
skips channel extraction and audio normalization and preserves the uploaded
audio. Injection uses this flag for recordings whose audio is already final.

The flag is all-or-nothing. To skip only normalization, set `normalizer` to
`none`; extraction and merging still run.

!!! note "Independent audio handling is planned"

    A planned setting would let extraction and normalization be enabled or
    disabled independently. Exact values and defaults are still to be decided.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/55)

## Other options

`dbistring`, `pubdir`, `inputglob`, `accessmethods`, and `workdir` also affect
cutting:

- `pubdir` and `accessmethods` locate the intermediate collection;
- `inputglob` locates raw files;
- `workdir` holds temporary files;
- `dbistring` is required.

## Example

```perl
$audio_multiplex_mode = 'stereo';
$normalizer = 'ffmpeg';
$input_profile = 'webm';
$cut_fixups = [];
```

## Common failures

- **The backup audio channel is missing.** Check `audio_multiplex_mode`
  against the recording system.
- **A normal stereo track is treated as two channels.** Set the mode to
  `none`.
- **Normalization did not happen.** Check the `normalizer` value, the
  `keep_audio` flag, and the cut log for `normalization failed, skipping...`.
- **A fixup aborts the cut.** Run the command manually with the main file and
  check its exit status.
- **Re-encoded fragments do not concatenate.** Set `input_profile` to match
  the raw encoder.
- **A cut has no pre or post fragment.** This is expected when the raw files
  do not extend beyond the talk.

## See also

- [Cutting](../media-processing/cutting.md)
- [`sreview-cut`](../cli/sreview-cut.md)
- [Encoding profiles](../media-processing/profiles.md)
- [Configuration options](all-options.md)
