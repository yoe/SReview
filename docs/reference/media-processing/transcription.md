# Transcription

**Audience:** administrators who want subtitles or a text transcript for the
published video.

`sreview-transcribe` optionally creates a WebVTT transcript from the final
transcode output. It runs an external speech-to-text command and stores the
result next to the published video in the output collection.

The state runs after `announcing` and before `syncing`. A deployment that
does not need transcripts can configure the `transcribing` state as
`sreview-skip`.

## What it does

For a talk:

1. Set the state to `transcribing` and progress to `running`.
2. Build the output subdirectory from `output_subdirs`, using the same
   fields as [`sreview-transcode`](transcoding.md).
3. Read the source video from the output collection:
   `<outputdir>/<output subdirectories>/<slug>.<transcribe_source_extension>`.
4. Render `transcribe_command` with the input filename and its directory, and
   run the command. The command's exit status is not checked.
5. Expect the command to write `<basename>.vtt` in that same directory.
   Success is inferred from the presence of that file, so a stale VTT can be
   treated as a new result.
6. Attempt to store the VTT as
   `<outputdir>/<output subdirectories>/<slug>.vtt` and set progress to
   `done`.

!!! bug "The generated VTT is deleted on direct access"

    With the `direct` access method, resolving the destination filename
    removes the VTT that was just written. The command still sets progress to
    `done`, so the talk appears transcribed but no VTT remains. The VTT should
    remain in the output collection.

    Workaround: use a two-level source extension such as `av1.webm` for an
    output named `<slug>.av1.webm`. The generated `<slug>.av1.vtt` then differs
    from the final `<slug>.vtt`, so the move does not target itself.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/47)

!!! note "Checking the transcription command exit status is planned"

    A failed command should set progress to `failed` and record the error in
    `commentlog`, rather than relying on the VTT file.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/46)

It does not change the talk state; the dispatcher advances the talk according
to `state_actions`, normally from `transcribing` to `syncing`.

The source is the final output file, not the cut `main.mkv` or the preview.
Run `sreview-transcode` or `sreview-notranscode` first.

## Command template

`transcribe_command` is a [Mojo::Template](https://metacpan.org/pod/Mojo%3A%3ATemplate)
rendered with two variables:

| Variable | Value |
|---|---|
| `input_filename` | Full path of the source video in the output collection. |
| `output_dir` | Directory containing that source video. |

The example shipped in the command POD uses `openai-whisper`:

```perl
$transcribe_command = '/venv/bin/whisper --language en --output_format vtt --model tiny --output_dir <%== $output_dir %> <%== $input_filename %>';
```

Whisper writes `<basename>.vtt` in `output_dir`, which is the name the
command expects.

The rendered command is passed to the shell as one string. Quote paths and
arguments in the template if they can contain spaces or shell
metacharacters.

## Source extension

`transcribe_source_extension` selects the published file to transcribe. It
defaults to `webm`, which matches the default output profile.

!!! bug "Only .webm source extensions are handled"

    The command currently strips the literal `.webm` suffix, so an MP4 source
    expects `<slug>.mp4.vtt` while the transcriber writes `<slug>.vtt`. The
    command then fails with `could not find ...vtt`.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/45)

## State setup

Configure `transcribing => 'sreview-transcribe <%== $talkid %>'` in the
`state_actions` map. To skip transcription, use
`transcribing => 'sreview-skip <%== $talkid %>'` instead.

See the [state machine](../state-machine.md) for the surrounding sequence.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |
| `outputdir` | `/srv/sreview/output` | Output collection that holds the source video and receives the VTT. |
| `output_subdirs` | `["event","room","date"]` | Path components below `outputdir`. |
| `transcribe_command` | _unset_ | Mojo template for the transcription command. Required when transcription is enabled. |
| `transcribe_source_extension` | `webm` | Extension of the published source video. |
| `accessmethods` | `{"input":"direct","output":"direct","intermediate":"direct"}` | Access methods for the collections. |

`output_subdirs` supports `eventid`, `event`, `event_output`, `room`,
`room_output`, `date`, and `year`.

## Common failures

- **`no transcribe_command in config`.** Set `transcribe_command`, or
  configure `transcribing` as `sreview-skip`.
- **The source video is missing.** Check that transcription runs after a
  successful transcode, and that `transcribe_source_extension` matches the
  published file.
- **`could not find ...vtt`.** The command must write `<basename>.vtt` in
  `output_dir`. Check the template's output options and filename.
- **Progress stays `running`.** The command failed or did not produce the
  expected VTT. Inspect the command output and the output directory.
- **The published source is not a `.webm` file.** Transcription currently
  only supports `.webm` sources.

## See also

- [Enable transcription and subtitles](../../how-to/transcription-subtitles.md)
- [`sreview-transcribe`](../cli/sreview-transcribe.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-notranscode`](../cli/sreview-notranscode.md)
- [`sreview-skip`](../cli/sreview-skip.md)
- [Transcoding](transcoding.md)
- [No-transcode output](notranscode.md)
- [Media processing overview](index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 8: Transcoding and publishing](../../tutorial/08-transcoding-publishing.md)
