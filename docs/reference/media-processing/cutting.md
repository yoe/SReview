# Cutting

**Audience:** administrators and operators who need to understand what
`sreview-cut` produces and why.

`sreview-cut` runs while a talk is in the `cutting` state. It reads the raw
files that overlap the talk, applies the current review corrections, and
writes the cut fragments and review assets to the intermediate collection.
It does not produce the browser-playable previews or the final transcoded
output; those are later stages.

## Inputs and outputs

The command takes a talk ID:

```text
sreview-cut TALKID
```

It is normally started by the dispatcher from `state_actions`. Running it
manually is useful for diagnosis, but the talk should be in `cutting`.

The intermediate collection receives, under the talk's relative name:

| File | Purpose |
|---|---|
| `main.mkv` | The main talk fragment |
| `pre.mkv` | Up to 20 minutes of context before the talk, when footage exists |
| `post.mkv` | Up to 20 minutes of context after the talk, when footage exists |
| `audio0.wav`, `audio0.mp3`, `audio0.ogg` | Sample of the main audio channel |
| `audio1.wav`, `audio1.mp3`, `audio1.ogg` | Sample of the backup audio channel |
| `audio2.wav`, `audio2.mp3`, `audio2.ogg` | Sample of both audio channels mixed |
| `pre.png`, `post.png`, `sorry.png` | Credit previews for configured SVG templates |
| `pre.webm`, `post.webm`, `sorry.webm` | Credit previews for configured Synfig templates |

The audio samples are taken from the middle 60 seconds of the main video, or
from the whole main video when it is shorter. The review page uses them to
choose the audio channel.

`sreview-cut` removes the talk's existing intermediate files before it
starts, so a re-cut begins from a clean directory. It does not publish or
transcode the result.

## Fragments and corrections

Cutting uses the talk's `avs_video_fragments`, which selects raw files by
room and active stream and applies the current corrections. The relevant
correction properties are:

- `offset_start`: shifts the talk window earlier or later;
- `length_adj`: changes the length of the main window;
- `offset_audio`: shifts audio for A/V sync and extends fragments as needed;
- `audio_channel`: selects the audio channel written into the cut.

The main fragment is required. A talk with no main fragment cannot produce
`main.mkv`. Pre and post fragments are optional; they are absent when the
raw files do not cover the surrounding 20-minute window, and stale `pre.mkv`
or `post.mkv` files are removed.

Gaps between raw files are skipped: the cut concatenates only the parts that
actually overlap the talk or its context window. The review page uses the
same overlap data to map positions in the cut back to real-world timestamps.

## How fragments are extracted

For each overlapping raw file:

- If the wanted fragment starts at the beginning of the raw file,
  `sreview-cut` stream-copies the video and audio. If the wanted duration is
  shorter than the raw file, it limits the output duration.
- If the wanted fragment starts inside the raw file, it uses
  `Media::Convert::AccurateCut` to start at a keyframe. This re-encodes only
  what is needed for an accurate cut. `input_profile` (resolved with
  `extra_profiles`) controls how AccurateCut re-encodes the video; it does
  not select a decoder profile.
- A fragment shorter than one video frame is skipped.

!!! warning "Keep input_profile aligned with the raw encoder"

    `input_profile` must match the relevant settings of the encoder used for
    the raw input files. A mismatch can make the re-encoded fragment fail to
    concatenate correctly with the copied video, and SReview may create
    corrupt files.

    If `input_profile` is not set, each AccurateCut re-encode uses the raw
    input file being cut as its profile. This works for some codecs, such as
    VP9, but `Media::Convert::Asset` cannot detect the relevant encoder
    options reliably for others, such as MP4/H.264. Set `input_profile`
    explicitly for those inputs.

The pre, main, and post segments are then concatenated with stream copy into
`pre.mkv`, `main.mkv`, and `post.mkv`.

## Audio handling

`audio_multiplex_mode` describes how the primary and backup audio are stored
in the input:

- `stereo`: the primary audio is the left channel and the backup audio is
  the right channel.
- `stream`: the primary audio is the first audio stream and the backup is
  the second audio stream.
- `none`, or any other value: there is one audio stream; if it is stereo,
  the right channel is not the backup.

Unless the talk has the `keep_audio` flag, `sreview-cut` extracts the audio
channel selected by the `audio_channel` correction into the main video and
normalizes it with `normalizer`. The default channel is 0 (main); 1 is the
backup channel and 2 is both mixed. If normalization fails, the command logs
the failure and continues without normalization.

`keep_audio` disables extraction and normalization together. To skip only
normalization, set `normalizer` to `none`; to skip both, set the flag.

!!! note "Independent audio handling is planned"

    A planned setting would let extraction and normalization be enabled or
    disabled independently. Exact values and defaults are still to be decided.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/55)

If the `offset_audio` correction is nonzero, the command applies A/V sync
correction to the pre, main, and post videos after channel extraction and
normalization.

## Fixups and credits

After the main file is written, `cut_fixups` commands run in order. The main
video filename is appended as the final argument. A failing fixup command
aborts the cut.

`sreview-cut` also prepares credit previews for configured preroll,
postroll, and apology templates. These are previews for the review page; the
final video credits are added by `sreview-transcode`.

## Progress and state

At the start, `sreview-cut` sets the talk's progress to `running` if it is in
the `cutting` state. On success it sets progress to `done` and records the
actual `prelen` and `postlen`. It does not change the talk state; the
dispatcher advances the talk according to `state_actions`, normally to
`generating_previews`.

If the talk has the `is_injected` flag, the command refuses to re-cut it,
sets progress to `failed`, and records `tried to re-cut an injected talk` in
the talk comments. Injected recordings follow the injection path instead.

## Configuration

The main options are `inputglob`, `pubdir`, `accessmethods`, `workdir`,
`normalizer`, `input_profile`, `extra_profiles`, `cut_fixups`,
`canonical_duration`, `audio_multiplex_mode`, and `dbistring`. The full list
and descriptions are in the [`sreview-cut` reference](../cli/sreview-cut.md)
and the [configuration options](../configuration/all-options.md).

`input_profile` is also used by `sreview-transcode` when it creates preroll
and postroll videos, so the same alignment with the raw encoder applies
there.

Temporary files are created under `workdir` and removed when the command
finishes.

## Common failures

- **No main fragment.** Check detection, `raw_talks`, the room, the active
  stream, and the schedule times. Without a main fragment, cutting cannot
  produce `main.mkv`.
- **An injected talk is being cut again.** Check the `is_injected` flag; use
  the injection path for that recording.
- **The backup audio is missing.** Check `audio_multiplex_mode`. Use
  `stream` for separate audio streams.
- **A fixup command failed.** Check the command in `cut_fixups`, its
  permissions, and the log output.
- **Normalization was skipped.** The command continues without
  normalization when the normalizer fails; inspect the log.
- **The intermediate collection cannot be written.** Check `pubdir`,
  `accessmethods`, permissions, and free space.
- **The cut has no pre or post video.** This is expected when the raw files
  do not cover the context window.

## See also

- [Apply a custom cut fixup](../../how-to/cut-fixups.md)
- [Handle stereo versus separate audio streams](../../how-to/audio-streams.md)
- [Change audio normalization](../../how-to/audio-normalization.md)
- [`sreview-cut`](../cli/sreview-cut.md)
- [`sreview-previews`](../cli/sreview-previews.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [Media processing overview](index.md)
- [Detection and filename conventions](../detection/index.md)
- [Files and collections](../files/index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 6: Cutting and previews](../../tutorial/06-cutting-previews.md)
