# Enable transcription and subtitles

**Goal:** generate a WebVTT transcript from a published SReview video.

**Audience:** system administrators.

## When to use this

Use this when the published video should have subtitles or a text transcript.
`sreview-transcribe` runs an external speech-to-text command and expects the
result as `<slug>.vtt` next to the published video.

The source is the final output file, not the cut's `main.mkv` or the review
preview. Transcoding or publishing must succeed first.

## Prerequisites

- A working transcode or no-transcode publish path.
- The published source video in the output collection.
- An external speech-to-text command that can write WebVTT.
- The command installed for the `sreview` user, with any models or language
  data it needs.
- Permission to edit `/etc/sreview/config.pm` and run
  `sreview-transcribe`.

## Steps

### 1. Confirm the published source

The default source extension is `webm`:

```perl
$transcribe_source_extension = 'webm';
```

Run `sreview-transcode` or `sreview-notranscode` first. The command looks for:

```text
<outputdir>/<output subdirectories>/<slug>.<transcribe_source_extension>
```

Transcription currently only supports `.webm` sources. Make sure the output
profile produces a WebM file, or adjust the workflow so a WebM source exists.

### 2. Install and test the speech-to-text command

Install the transcriber outside SReview. The example command uses
[`openai-whisper`](https://github.com/openai/whisper):

```bash
/venv/bin/whisper --help
```

Test it manually on a short file first. The command must write
`<basename>.vtt` in the directory passed as its output directory.

### 3. Configure the command template

Edit `/etc/sreview/config.pm`:

```perl
$transcribe_command =
    '/venv/bin/whisper --language en --output_format vtt --model tiny '
    . '--output_dir <%== $output_dir %> <%== $input_filename %>';
```

The template receives:

| Variable | Value |
|---|---|
| `$input_filename` | Full path of the published source video. |
| `$output_dir` | Directory containing that video. |

The rendered command is passed to the shell as one string. Quote paths and
arguments in the template if they can contain spaces or shell metacharacters.

The transcriber must produce `<basename>.vtt` in `$output_dir`. For a source
named `quickstart-talk.webm`, the expected file is
`quickstart-talk.vtt`.

### 4. Enable the transcribing state

Edit `/etc/sreview/config.pm`:

```perl
$state_actions->{transcribing} =
    'sreview-transcribe <%== $talkid %>';
```

The dispatcher runs it when the talk enters `transcribing`, normally after
announcing and before syncing. To disable transcription, use:

```perl
$state_actions->{transcribing} = 'sreview-skip <%== $talkid %>';
```

### 5. Run transcription

Let the dispatcher process the talk, or run the command directly for a test:

```bash
sudo -u sreview sreview-transcribe <talkid>
```

The command sets the talk to `transcribing`/`running`, runs the transcriber,
moves or uploads the VTT to `<slug>.vtt`, and sets progress to `done`. It does
not change the talk state; the dispatcher advances it.

## Verify

Check that the VTT exists in the output collection:

```bash
sudo find /srv/sreview/output/testevent/main/2026-06-01 \
  -maxdepth 1 -name '*.vtt' -print
```

Check that it is a valid WebVTT file:

```bash
head -5 /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.vtt
```

The first line should be `WEBVTT`, followed by cue timestamps and text. Play the
published video and confirm that the subtitle track loads in the player or in a
WebVTT-capable viewer.

Check progress:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress from talks where id = <talkid>;"
```

Progress should be `done`; the state remains `transcribing` until the
dispatcher advances it.

!!! bug "The generated VTT is deleted on direct access"

    With the `direct` access method, resolving the destination filename
    removes the VTT that was just written. Progress can still be `done` while
    no VTT remains.

    Workaround: use a two-level source extension such as `av1.webm`; the
    generated `<slug>.av1.vtt` then differs from the final `<slug>.vtt`.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/47)

## Roll back

Disable transcription for future talks:

```perl
$state_actions->{transcribing} = 'sreview-skip <%== $talkid %>';
```

Remove the generated VTT from the output collection if it is no longer wanted.
If a talk was already advanced, reset its state through the overview only after
confirming no worker is still running.

## Notes

- The transcriber is external. SReview does not install or ship a speech-to-text
  engine, models, or language data.
- The command runs as a shell string. Quote paths carefully.
- The command's exit status is not checked. Remove any stale
  `<basename>.vtt` before retrying so an old file is not treated as success.
- The command must write `<basename>.vtt` in `$output_dir`; a different filename
  or directory is not picked up.
- Transcription uses the published output, not the cut or preview. Re-transcode
  or re-publish before retrying if the source is missing.
- Do not use `cleanup = output` or `all` before transcription; upload-mode
  cleanup removes the source file. See
  [Cleanup and removal](../reference/media-processing/cleanup.md).
- `transcribe_source_extension` defaults to `webm`.
- Large models and long recordings need CPU or GPU time; make sure the
  transcribing step has enough time and resources in the dispatcher or
  scheduler.
- Subtitles are stored as a separate WebVTT file. They are not muxed into the
  video container.
- Tested on Debian 13 with SReview 0.12.0-1.

!!! bug "Only .webm source extensions are handled"

    The command currently strips the literal `.webm` suffix, so an MP4 source
    expects `<slug>.mp4.vtt` while the transcriber writes `<slug>.vtt`. The
    command then fails with `could not find ...vtt`.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/45)

## Related

- [Transcription](../reference/media-processing/transcription.md)
- [`sreview-transcribe`](../reference/cli/sreview-transcribe.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [Publish cut or injected files directly](publish-directly.md)
- [State machine](../reference/state-machine.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
