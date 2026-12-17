# Previews

**Audience:** administrators and operators who need to understand what
`sreview-previews` produces and why a review page may not play a video.

`sreview-previews` runs while a talk is in the `generating_previews` state.
It reads the main, pre, and post fragments produced by
[`sreview-cut`](cutting.md), checks their codecs, and writes
browser-playable preview files next to them in the intermediate collection.
It does not cut or transcode the final output.

## What it does

For each of the talk's `pre`, `main`, and `post` fragments:

1. Look for the fragment's `.mkv` file in the intermediate collection.
   Missing fragments are skipped.
2. Inspect the video and audio codecs.
3. If the codecs are already browser-compatible and
   `force_preview_transcode` is off, copy the streams into an MP4 or WebM
   container.
4. Otherwise, transcode the fragment to the `vp8_lq` profile and write a
   WebM file.

At the start, the command sets the talk's state to `generating_previews` and
its progress to `running`. On success it sets progress to `done`; the
dispatcher then advances the talk according to `state_actions`, normally to
`notification`.

## Compatibility and output format

The command chooses the container from the codecs, not from
`preview_exten`:

| Cut video and audio | Action | Preview file |
|---|---|---|
| VP8 + Vorbis | Copy | `.webm` |
| VP9 + Vorbis | Copy | `.webm` |
| VP9 + Opus | Copy | `.webm` |
| H.264 + AAC | Copy | `.mp4` |
| Any other combination | Transcode to `vp8_lq` | `.webm` |
| `force_preview_transcode` enabled | Transcode to `vp8_lq` | `.webm` |

The preview file has the same relative name as the cut fragment, with the
preview extension:

```text
<relative>/pre.webm   or   <relative>/pre.mp4
<relative>/main.webm  or   <relative>/main.mp4
<relative>/post.webm  or   <relative>/post.mp4
```

`preview_exten` is not read by `sreview-previews`. The review page uses it to
build the video URLs, so it must match the extension that was actually
written: `mp4` for H.264/AAC copies, and `webm` for VP8/VP9 copies or
transcoded previews.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |
| `pubdir` | `/srv/sreview/web/public` | Intermediate collection holding the cut files and previews. |
| `accessmethods` | `{"input":"direct","intermediate":"direct","output":"direct"}` | Access method for the intermediate collection. |
| `force_preview_transcode` | `0` | Always transcode to `vp8_lq`, even when the cut is already browser-compatible. |
| `extra_profiles` | `{}` | Custom profiles available when resolving the preview transcode profile. |
| `preview_exten` | `webm` | Extension the review page expects for preview files. Not read by `sreview-previews`. |

The preview files must be reachable over HTTP(S) by the reviewer's browser.
They are served from the intermediate collection at the `vid_prefix` URL
prefix; see
[serving the intermediate collection](../concepts/architecture.md#serving-the-intermediate-collection).

## Progress and state

The command sets the state to `generating_previews` and progress to `running`
at the start. It sets progress to `done` after processing the fragments. It
does not set the next state; the dispatcher does that.

A missing `pre.mkv` or `post.mkv` is normal when the raw recordings do not
cover the context window. A missing `main.mkv` means the cut did not produce
a main fragment; the review page will have no main video.

Preview generation does not remove a preview with the other extension. If a
later run writes a different container, an older `.webm` or `.mp4` can
remain. A re-cut clears the talk's intermediate directory.

## Common failures

- **The review page has no video.** Check that `preview_exten` matches the
  file that exists (`mp4` or `webm`), and that `vid_prefix` serves the
  intermediate collection.
- **The preview was transcoded when it did not need to be.**
  `force_preview_transcode` is enabled, or the cut codecs are not one of the
  combinations in the compatibility table.
- **There is no main preview.** Check that `sreview-cut` produced
  `main.mkv`.
- **An old preview is shown.** Preview generation does not remove the other
  container extension; re-cut if you need to clear stale files.
- **The preview transcode failed.** Check `extra_profiles` and the
  `vp8_lq` profile, and inspect the script output.
- **The intermediate collection cannot be written.** Check `pubdir`,
  `accessmethods`, permissions, and free space.

## See also

- [Cutting](cutting.md)
- [`sreview-previews`](../cli/sreview-previews.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [Media processing overview](index.md)
- [Files and collections](../files/index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 6: Cutting and previews](../../tutorial/06-cutting-previews.md)
