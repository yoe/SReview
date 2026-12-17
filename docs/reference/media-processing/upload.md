# Upload and publishing

**Audience:** administrators who need to get final output to a web server,
object store, or other publishing location.

`sreview-upload` runs the configured file actions for a talk. It handles
three modes: publishing output, synchronizing additional files, and removing
published output.

## Modes

| Mode | Argument | State set | Action list | Files |
|---|---|---|---|---|
| Upload | `upload` (default) | `uploading` | `upload_actions` | One per output profile |
| Sync | `sync` | `syncing` | `sync_actions` | One per extension in `sync_extensions` |
| Remove | `remove` | `remove` | `remove_actions` | One per output profile |

The command sets progress to `running`, runs the actions, optionally cleans
up files according to `cleanup`, and sets progress to `done`. It does not set
the final state; the dispatcher advances the talk according to
`state_actions`.

The normal state flow is:

- upload: `uploading` → `publishing` → `notify_final`;
- sync: `syncing` → `done`;
- remove: `remove` → `removing` → `waiting_for_files`.

The dispatcher checks `published_headers` and `eventurl_format` while a talk
is in `publishing` or `removing`. Without those settings, those waiting
stages complete automatically. See the [state machine](../state-machine.md).

## Actions

Each action is a two-dimensional array: an array of commands, each an array
of command components. Commands run without a shell. Every component is
rendered as a Mojo template with:

| Variable | Meaning |
|---|---|
| `$file` | The path returned by the [`valid_path_filename`](../../developer/internal-api/files/access.md#valid_path_filename) method on the [`SReview::Files::Access::Base`](../../developer/internal-api/files/access.md) file object. For direct access this is the normal path; other access methods may use a downloaded temporary file. |
| `$relative_file` | The file's [`relname`](../../developer/internal-api/files/access.md#relname) within the collection. |
| `$base` | The file's [`basepath`](../../developer/internal-api/files/access.md#basepath). |
| `$talk` | The [`SReview::Talk`](../../developer/lifecycle/talk-object.md) object for the talk. |

The default `upload_actions`, `sync_actions`, and `remove_actions` are
`echo` placeholders. They do not copy, publish, or remove anything. Configure
real commands for the modes you use.

An upload action that preserves `output_subdirs` on a web server:

```perl
$upload_actions = [
  [ 'rsync', '-avR', '<%== $base %>/./<%== $relative_file %>',
    'webserver:/srv/video/' ],
];
```

Use the output file's `$relative_file`, not the talk's intermediate
[`relative_name`](../../developer/lifecycle/talk-object.md#relative_name).
The latter is a nonce-based path for the working collection.

!!! bug "Action failures are not detected"

    `sreview-upload` currently runs each action with `system` and ignores the
    exit status. A failed upload, sync, or remove action does not stop the
    run, does not prevent cleanup, and still leaves progress `done`. It
    should stop on failure, skip cleanup, and leave progress `failed`.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/38)

!!! warning "The mode's action list is required"

    Uploading is configured through `upload_actions`; sync and remove use
    `sync_actions` and `remove_actions`. The command sets the state and
    progress to `running` before it checks the action list. With an empty
    list it exits immediately and leaves progress at `running`. This is a
    configuration fault, not a completed upload; configure the actions for
    the mode you use.

## Output files

In upload and remove modes, the file path is:

```text
<outputdir>/<output_subdirs>/<slug>.<profile extension>
```

`output_profiles` supplies the profiles and therefore the extensions.
`extra_profiles` supplies custom profile definitions. `output_subdirs`
supports `eventid`, `event`, `event_output`, `room`, `date`, and `year`.

In sync mode, the extensions come from `sync_extensions` instead.

!!! note "Raw file for profile-extension lookup"

    Upload and remove modes resolve output extensions from the first raw file
    with an empty stream for the event. An injected-only event with no such
    raw file is an edge case: the command may fail before running the
    actions. Ensure a stream-less raw file exists for the event if you use
    these modes in that setup.

## Cleanup

`cleanup` controls what is removed after the actions:

- `none`: remove nothing;
- `previews`: in upload mode, remove the intermediate main, pre, and post
  videos, credit images, and audio samples;
- `output`: remove output files; the cleanup code also targets multipass
  logs, so check the output collection to confirm what was removed. This
  only matters for the `direct` access method; other access methods do not
  store the log in the collection;
- `all`: both of the above.

`output` and `all` apply in every mode. In upload mode they run before
`transcribing`, so the output file is gone when `sreview-transcribe` needs it.

Cleanup is performed by the upload command, not by the dispatcher.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |
| `event` | _unset_ | Event whose talks are handled. Required for raw-file lookup and output data. |
| `upload_actions`, `sync_actions`, `remove_actions` | `echo` placeholders | Action arrays for each mode. |
| `output_profiles` | `["webm"]` | Output profiles whose extensions are published or removed. |
| `output_subdirs` | `["event","room","date"]` | Path components below `outputdir`. |
| `extra_profiles` | `{}` | Custom profile definitions. |
| `sync_extensions` | _unset_ | Extensions processed in sync mode. Required for sync. |
| `cleanup` | `none` | Cleanup policy after actions. |
| `inputglob`, `pubdir`, `outputdir`, `accessmethods` | see configuration reference | Collections used to locate files. |
| `published_headers`, `eventurl_format` | _unset_ | Used by the dispatcher to confirm publishing or removal. |

## Common failures

- **Nothing was published.** The default actions are `echo`; configure real
  upload commands.
- **The upload command failed but progress is `done`.** The current command
  does not check action exit status. Inspect the printed command and the
  destination.
- **Progress stays `running` after an upload attempt.** The action list for
  that mode is empty. This is a configuration fault; configure
  `upload_actions` (or the mode's action list).
- **An injected-only event fails before the actions run.** Check that a raw
  file with an empty stream exists for the event so output extensions can be
  resolved.
- **An output file is missing.** Check `output_profiles`,
  `output_subdirs`, the talk slug, and the output collection.
- **Sync mode fails immediately.** Set `sync_extensions` and
  `sync_actions`.
- **The published video is not visible yet.** Check `published_headers` and
  `eventurl_format`; the dispatcher waits for the output URL while the talk
  is in `publishing` or `removing`.
- **The output collection cannot be read or written.** Check `outputdir`,
  `accessmethods`, permissions, and free space.

## See also

- [`sreview-upload`](../cli/sreview-upload.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-notranscode`](../cli/sreview-notranscode.md)
- [`sreview-copy`](../cli/sreview-copy.md)
- [Media processing overview](index.md)
- [Files and collections](../files/index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 8: Transcoding and publishing](../../tutorial/08-transcoding-publishing.md)
