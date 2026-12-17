# Cleanup and removal

**Audience:** operators who manage storage growth or need to unpublish a
finished video.

Two related mechanisms control what happens to files after a talk has been
processed:

- **Cleanup** removes intermediate and output files after
  [`sreview-upload`](../cli/sreview-upload.md) runs its actions.
- **Removal** runs `remove_actions` and moves the talk through the `remove`
  and `removing` states so that a published video can be taken down.

Cleanup covers the "all work is done, we no longer need the intermediate
files" case. It keeps disk use low, at the cost of needing a new pass through
the entire media pipeline if final review later finds a problem. Removal
covers the "final review found a problem, so remove the published file and go
back to review" case.

The two are independent. Without a final review stage, a deployment can use
cleanup without removal. With plenty of available storage, it can use removal
without cleanup.

For the upload, sync, and remove command modes themselves, see
[Upload and publishing](upload.md).

## File lifecycle

| Stage | Collection | Typical files |
|---|---|---|
| Input | `input` (`inputglob`) | Raw recordings. |
| Cut and previews | `intermediate` (`pubdir`) | `main`, `pre`, and `post` `.mkv` fragments; preview `.webm` or `.mp4` files; `pre.png`, `post.png`, and `sorry.png`; `audio0`, `audio1`, and `audio2` in `.wav`, `.mp3`, and `.ogg`. |
| Transcode | `output` (`outputdir`) | One `<slug>.<extension>` per output profile, and a multipass log with `direct` access. |
| Publishing | External destination | Files copied by `upload_actions`. |

Cleanup only removes files from the intermediate and output collections.
Files already copied to an external web server, object store, or mirror are
not touched; `remove_actions` is responsible for those.

## Cleanup policy

`cleanup` has four values:

| Value | Intermediate files | Output files |
|---|---|---|
| `none` (default) | Keep | Keep |
| `previews` | Remove, upload mode only | Keep |
| `output` | Keep | Remove |
| `all` | Remove, upload mode only | Remove |

With `previews` or `all` in upload mode, the command removes:

- `main.mkv`, `main.webm`, and `main.mp4`;
- `pre.mkv`, `pre.webm`, `pre.mp4`, and `pre.png`;
- `post.mkv`, `post.webm`, `post.mp4`, and `post.png`;
- `sorry.png`;
- `audio0`, `audio1`, and `audio2` in `.wav`, `.mp3`, and `.ogg`.

With `output` or `all`, the command removes each configured output file and
also tries to remove a multipass log. The multipass log only exists in the
collection with the `direct` access method; other access methods do not store
it there.

Cleanup runs after the actions and before progress is set to `done`.

If the action list for the current mode is empty, the command exits before
cleanup. Configure `upload_actions`, `sync_actions`, or `remove_actions` if you
rely on cleanup.

!!! bug "Action failures do not stop cleanup"

    `sreview-upload` currently ignores action exit status. Cleanup still runs
    after a failed action, and progress is still set to `done`. It should stop
    on failure, skip cleanup, and leave progress `failed`.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/38)

!!! warning "Output cleanup runs in every mode"

    The intermediate half of cleanup runs only in upload mode. The output
    half is checked in every mode, so `cleanup = output` or `all` also
    removes the files processed by sync and remove actions.

    In upload mode, cleanup runs before `transcribing`. With
    `cleanup = output` or `all`, the output file is removed before
    transcription, so `sreview-transcribe` has no source file. That
    combination is probably not usable with transcription.

## Removal flow

`sreview-upload TALKID remove` runs the removal action for each output
profile and sets the talk to the `remove` state. The dispatcher then advances
to `removing`, where SReview waits for the removal of the published output to
become visible. When it does, the talk returns to `waiting_for_files`.

```text
remove -> removing -> waiting_for_files
```

`remove_actions` uses the same two-dimensional command format as the upload
actions. Its default is an `echo` placeholder, which does not remove
anything. Configure real removal commands for the publishing destination.

If `published_headers` and `eventurl_format` are configured, the dispatcher
checks the published URL while the talk is in `removing`. Without those
settings, the waiting stage completes automatically. See the
[state machine](../state-machine.md).

## Remote collections

The access method changes what cleanup can delete:

- With `direct`, output files and multipass logs are ordinary files in the
  collection path, and deletion is immediate.
- With `S3` or `SFTP`, deletion goes through the collection implementation.
  The multipass log is not stored in the collection, so there is nothing to
  delete for it.
- `HTTP` and `HTTP::nginx::JSON` are read-only and are not output backends.

Removal actions should address the destination that actually serves the
published video, which may be outside the output collection entirely.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `cleanup` | `none` | Cleanup policy: `none`, `previews`, `output`, or `all`. |
| `output_profiles` | `["webm"]` | Determines the output extensions that cleanup targets. |
| `output_subdirs` | `["event","room","date"]` | Determines output paths. |
| `extra_profiles` | `{}` | Custom profiles used to resolve output extensions. |
| `sync_extensions` | _unset_ | File extensions processed in sync mode. |
| `pubdir` | `/srv/sreview/web/public` | Intermediate collection. |
| `outputdir` | `/srv/sreview/output` | Output collection. |
| `accessmethods` | `{"input":"direct","output":"direct","intermediate":"direct"}` | Access methods for the collections. |
| `remove_actions` | `echo` placeholder | Commands that unpublish an output file. |
| `published_headers`, `eventurl_format` | _unset_ | Used by the dispatcher to confirm removal. |

!!! note "Skipping upload-mode cleanup is planned"

    An option to leave output files in place after upload mode is planned, so
    transcription can read them and cleanup can run later in sync or remove
    mode.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/48)

## Common failures

- **The disk fills up.** `cleanup` is `none`, the action list for the mode is
  empty, or the files are in a collection that cleanup does not target.
- **Published files disappear after upload.** `cleanup = output` or `all`
  removed the output files after the actions. Use a separate destination, or
  choose `none` or `previews`.
- **Synced files disappear.** Output cleanup also runs after sync actions.
  Check the output half of `cleanup` before enabling sync.
- **A multipass log remains.** This can only happen with `direct` access;
  check the output collection and the log naming.
- **`remove` did not unpublish anything.** `remove_actions` is still the
  default `echo` placeholder, or the command does not target the published
  location.
- **The talk stays in `removing`.** Check `published_headers` and
  `eventurl_format`, and whether the published URL actually disappeared.
- **A removal action failed.** Check the printed command and its exit status;
  the command should stop before cleanup and leave progress `failed`.
- **The talk does not return to `waiting_for_files`.** The `removing` waiting
  stage has not completed; check the published-URL settings and the
  dispatcher.

## See also

- [`sreview-upload`](../cli/sreview-upload.md)
- [Upload and publishing](upload.md)
- [Transcoding](transcoding.md)
- [Encoding profiles](profiles.md)
- [Files and collections](../files/index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 8: Transcoding and publishing](../../tutorial/08-transcoding-publishing.md)
