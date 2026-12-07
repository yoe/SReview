# Media processing

**Audience:** administrators and operators who follow a talk from raw
recordings to reviewable and published media.

The media pipeline turns raw files into a cut, a browser-playable preview,
and final output. The dispatcher runs the per-state commands; each command
does its work and sets the talk's progress, and the dispatcher advances the
state.

| Stage | Command | Talk state | Main output |
|---|---|---|---|
| Cutting | [`sreview-cut`](../cli/sreview-cut.md) | `cutting` | `main`, `pre`, and `post` fragments, audio samples, and credit previews |
| [Preview generation](previews.md) | [`sreview-previews`](../cli/sreview-previews.md) | `generating_previews` | Browser-playable preview videos |
| [Transcoding](transcoding.md) | [`sreview-transcode`](../cli/sreview-transcode.md) | `transcoding` | Final output profiles with credits and metadata |
| [No-transcode path](notranscode.md) | [`sreview-notranscode`](../cli/sreview-notranscode.md) | `transcoding` | Preview files published without re-encoding or credits |
| [Upload and publishing](upload.md) | [`sreview-upload`](../cli/sreview-upload.md) | `uploading`, `publishing`, `syncing` | Files at their final URL |
| Removal | [`sreview-upload`](../cli/sreview-upload.md) | `remove`, `removing` | Published files removed |
| [Injection](injection.md) | [`sreview-inject`](../cli/sreview-inject.md) | `injecting` | A supplied recording replacing the raw files |
| [Transcription](transcription.md) | [`sreview-transcribe`](../cli/sreview-transcribe.md) | `transcribing` | Transcript or subtitle output |
| [Cleanup](cleanup.md) | `sreview-upload` | `uploading` | Intermediate or output files removed according to `cleanup` after the upload actions |

The section documents [cutting](cutting.md), [previews](previews.md),
[transcoding](transcoding.md), the [no-transcode path](notranscode.md),
[upload and publishing](upload.md), [injection](injection.md),
[transcription](transcription.md), [encoding profiles](profiles.md), and
[cleanup and removal](cleanup.md). For the state transitions between these
stages, see the
[state machine](../state-machine.md). For a guided example, see
[Tutorial chapter 6](../../tutorial/06-cutting-previews.md).

## Related reference

- [`sreview-cut`](../cli/sreview-cut.md)
- [`sreview-previews`](../cli/sreview-previews.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-notranscode`](../cli/sreview-notranscode.md)
- [`sreview-upload`](../cli/sreview-upload.md)
- [`sreview-inject`](../cli/sreview-inject.md)
- [`sreview-transcribe`](../cli/sreview-transcribe.md)
- [Encoding profiles](profiles.md)
- [Cleanup and removal](cleanup.md)
- [Files and collections](../files/index.md)
- [Configuration options](../configuration/all-options.md)
