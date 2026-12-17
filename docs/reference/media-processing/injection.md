# Injection

**Audience:** administrators and operators who receive an existing recording
for a scheduled talk instead of raw camera files.

Injection replaces a talk's source recording with an already-edited media
file. It bypasses detection and cutting: the file becomes the talk's
`main.mkv`, and the normal preview, review, and publishing pipeline continues
from there.

There are two entry points:

| Entry point | Use |
|---|---|
| `/i/<nonce>` web upload | A speaker or reviewer uploads a replacement file. |
| [`sreview-inject`](../cli/sreview-inject.md) `-i` _FILE_ `-t` _TALKID_ | An administrator injects a file directly. |

The web route is described in
[Tutorial chapter 9: Administration](../../tutorial/09-administration.md).

## Web upload

A non-administrator can upload only when the talk's `can_inject` flag is true
and the talk is in `preview` or an earlier state, or in `broken` or a later
state. Non-administrator uploads are not allowed while the talk is `injecting`;
an administrator can still load the page and upload in any state.

!!! bug "Injection access requirements are not fully enforced"

    The access requirements described here are not currently enforced correctly.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/33)

On upload, [`SReview::Web::Controller::Inject`](../../developer/internal-api/inject/)
does the following:

1. Stores the file in the collection named by `inject_collection`, under
   `injected/<relative directory>.<extension>`.
2. Creates an `injected` stream row in `raw_files` for the talk's room.
3. Sets the talk's `active_stream` to `injected`.
4. Sets the talk to `injecting` and commits the correction.

The uploaded file is checked against `inject_fatal_checks` before it is
committed. A failed check rejects the upload and leaves the talk unchanged.

The dispatcher then runs the `injecting` state action. For a web upload, that
action must call [`sreview-inject-job`](../cli/sreview-inject-job.md), which
locates the uploaded file and passes it to `sreview-inject`. The job helper is
glue between the web interface and the command, not a separate entry point.

## What sreview-inject does

`sreview-inject` selects the talk by numeric ID, nonce, or slug, then writes
the result to:

```text
<pubdir>/<relative_name>/main.mkv
```

`relative_name` is derived from the talk nonce and correction serial. See
[`SReview::Talk`](../../developer/internal-api/talk/#relative_name).

The command:

1. Sets the talk state to `injecting` and progress to `running`.
2. Deletes the talk's existing intermediate directory. If it does not exist,
   the file layer prints an "ignoring request to delete" message; this is
   harmless.
3. Decides whether to copy or transcode, as described below.
4. Stores `main.mkv`, sets the `is_injected` flag, sets `active_stream` to
   `injected`, records a correction, and marks the `injecting` state as done.

!!! bug "sreview-inject does not set active_stream to injected"

    The direct command currently leaves `active_stream` at its previous value.
    The `raw_talks` view matches `talks.active_stream` to `raw_files.stream`,
    so the injected raw file is not associated unless the web upload set the
    stream.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/44)

The dispatcher then advances the talk to `generating_previews`. From there
the normal pipeline takes over.

Injection overrides the current state. The command does not require the talk
to be in `preview`; a direct invocation moves any talk to `injecting`.

## Copy or transcode

`inject_transcode_skip_checks` controls whether the input is copied or
transcoded. It is a hash whose keys are video or audio attribute names and
whose values describe an acceptable value:

| Check form | Meaning |
|---|---|
| `{ min => N, max => M }` | Accept an inclusive numeric range. Both keys are required. |
| `{ val => V }` | Accept an exact string match. |

For example:

```perl
$inject_transcode_skip_checks = {
    video_width  => { min => 1280, max => 1920 },
    video_codec  => { val => 'h264' },
    audio_codec  => { val => 'aac' },
};
```

Keys must be attributes that exist on the input asset, such as
`video_width`, `video_height`, `video_codec`, `audio_codec`,
`audio_channel_count`, or `duration`. The list is defined by
[`Media::Convert::Asset`](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset).

- If every check passes, audio and video are stream-copied with `-c:v copy
  -c:a copy`.
- If any check fails, or an attribute has no value for the input, the input
  is transcoded.
- The default is an empty hash, so with no configured checks the input is
  always copied.

A check that has neither both `min` and `max` nor `val` is a configuration
error.

!!! bug "Malformed skip checks report a transcode but copy"

    A check with neither both `min` and `max` nor `val` currently prints that
    it will retranscode, but then stream-copies the input and reports success.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/42)

The transcode uses `input_profile` and `extra_profiles`. `input_profile` has
no default; configure it whenever a skip check can fail.

## Audio normalization

`-a` or `--audionormal` normalizes the audio before transcoding. It runs
`loudnorm` through a temporary directory below `workdir`, writes a
normalized intermediate file, and transcodes that.

The option has no effect on the copy path. It also only applies when a skip
check has already selected the transcode path.

## Web upload checks

`inject_fatal_checks` rejects an upload instead of allowing a later
transcode. It uses the same asset-attribute keys as
`inject_transcode_skip_checks`, with one extra form:

| Check form | Meaning |
|---|---|
| `{ min => N, max => M }` | Reject when the value is outside the range. |
| `{ val => V }` | Reject when the value does not string-equal `V`. |
| `{ talkattr_max => ATTR }` | Reject when the value is greater than or equal to the named talk attribute. |

`talkattr_max` primarily rejects uploads that would not fit the scheduled
slot. For example, comparing `duration` with the talk's `scheduled_length`
rejects a replacement that is longer than the schedule allows. The form is
generic: any numeric asset attribute can be compared with any numeric talk
attribute. See
[`SReview::Talk`](../../developer/internal-api/talk/#scheduled_length).

An undefined attribute, an out-of-range value, a mismatched value, or an
entry with no recognized check form rejects the upload with an error page.

## Dispatcher setup

For web uploads to work, the `injecting` state action must call
`sreview-inject-job`, which locates the uploaded file and passes it to
`sreview-inject`:

Configure `injecting => 'sreview-inject-job <%== $talkid %>'` in the
`state_actions` map.

`sreview-inject-job` requires the talk's `active_stream` to be `injected` and
looks up the uploaded file in `inject_collection` through `raw_files`. It
passes `--audionormal` unless the talk's `keep_audio` flag is true.

If `sreview-inject` exits non-zero, `sreview-inject-job` should report the
failure, set progress to `failed`, record the error in `commentlog`, and exit
non-zero.

!!! bug "sreview-inject-job ignores the exit status of sreview-inject"

    The helper currently runs `sreview-inject` with `system` and does not
    check the result. A failed injection is not reported and the talk is not
    marked failed.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/43)

## Effects on later stages

- `sreview-cut` refuses to re-cut an injected talk. It sets progress to
  `failed` and the comment to `tried to re-cut an injected talk`.
- The review page defaults to the `confirm` template for injected talks,
  unless `review_template` overrides it.
- `sync-states` uses the `is_injected` flag when reconciling talks between
  events.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |
| `pubdir` | `/srv/sreview/web/public` | Intermediate collection where `main.mkv` is written. |
| `inputglob` | `/srv/sreview/incoming/*/*/*` | Input collection used when `inject_collection` is `input`. |
| `inject_collection` | `input` | Collection that stores uploads: `input`, `pub`, or an `extra_collections` key. |
| `inject_transcode_skip_checks` | `{}` | Attribute checks that allow a stream copy. |
| `inject_fatal_checks` | `{}` | Attribute checks that reject a web upload. |
| `input_profile` | _unset_ | Profile used when the input must be transcoded. |
| `extra_profiles` | `{}` | Custom profile definitions. |
| `workdir` | `$TMPDIR` or `/tmp` | Parent directory for audio-normalization temporary files. |
| `accessmethods` | `{"input":"direct","output":"direct","intermediate":"direct"}` | Access methods for the collections. |
| `extra_collections` | _unset_ | Definitions for additional injection collections. |

## Common failures

- **The dispatcher fails with `require an input file name`.** The `injecting`
  action does not pass an input file. Configure
  `sreview-inject-job <%== $talkid %>` or another action that supplies `-i`.
- **`sreview-inject-job` fails with `talk not in correct stream`.** The
  talk's `active_stream` is not `injected`. Use the web interface or run
  `sreview-inject` directly with `-i` instead of `sreview-inject-job`.
- **A skip check is malformed.** Every check needs either both `min` and
  `max`, or `val`. Correct the configuration.
- **A skip-check or fatal-check entry crashes the command.** Use a valid
  `Media::Convert::Asset` attribute name; an unknown name has no value to
  compare.
- **A skip check fails and the command stops.** Set `input_profile`; the
  transcode path has no default profile.
- **The talk cannot be re-cut after injection.** That is intended.
  `sreview-cut` refuses injected talks so that the uploaded replacement is
  not overwritten.
- **The uploaded file is missing from the job.** Check `inject_collection`,
  `accessmethods`, and the `raw_files` row created by the upload.

## See also

- [`sreview-inject`](../cli/sreview-inject.md)
- [`sreview-inject-job`](../cli/sreview-inject-job.md)
- [Cutting](cutting.md)
- [Previews](previews.md)
- [Transcoding](transcoding.md)
- [Publish cut or injected files directly](../../how-to/publish-directly.md)
- [Inject an existing prerecording](../../how-to/inject-prerecording.md)
- [No-transcode output](notranscode.md)
- [Media processing overview](index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 9: Administration](../../tutorial/09-administration.md)
