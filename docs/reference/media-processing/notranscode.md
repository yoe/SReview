# No-transcode output

**Audience:** administrators who publish review-approved videos without
re-encoding them or adding credits.

`sreview-notranscode` is an alternative to [`sreview-transcode`](transcoding.md)
for the `transcoding` state. It copies the approved preview video to the
output collection with stream copy, using the same output layout as the
normal transcode path. It does not create credits, add metadata, or encode
the configured output profiles.

## What it does

For the talk:

1. Set progress to `running`.
2. Read `main.<preview_exten>` from the intermediate collection. This is the
   preview produced by [`sreview-previews`](previews.md), not the cut's
   `main.mkv`.
3. Stream-copy the video and audio into the output collection.
4. Write it as `<output-subdirs>/<slug>.<preview_exten>`.
5. Set progress to `done`.

It does not change the talk state; the dispatcher advances the talk
according to `state_actions`.

!!! bug "The no-transcode path copies the preview"

    The intended source is the cut's `main.mkv`. If `sreview-previews` had to
    transcode the cut, publishing the preview can be lower quality than the
    cut source.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/37)

## When to use it

Use the no-transcode path when SReview is mainly an upload and review system
for injected or already-final videos, and when credits and a high-quality
output transcode are not needed. Configure the `transcoding` state action to
call `sreview-notranscode` instead of `sreview-transcode`.

It is a good fit when:

- injection is the only expected input format, so the recording arrives
  through `sreview-inject` or `/i/<nonce>` and the reviewed preview is good
  enough to publish;
- review is automated with
  [`sreview-autoreview`](../cli/sreview-autoreview.md) and the output method
  is mostly copy-based, so publishing the approved preview avoids a second
  full transcode.

The path still requires a preview file. It does not publish the cut's
`main.mkv` directly.

## Differences from sreview-transcode

| | `sreview-transcode` | `sreview-notranscode` |
|---|---|---|
| Input | Cut `main.mkv` plus credits and apology | Preview `main.<preview_exten>` |
| Credits | Preroll, postroll, and apology | None |
| Metadata | Embedded from `metadata_templates` | Not added |
| Output profiles | Encoded from `output_profiles` | Stream copy of the preview |
| Output extension | Each output profile's extension | `preview_exten` |
| Credit configuration | `preroll_template` and `postroll_template` or `postroll` required | Not used |
| Encoding | Re-encodes as needed for each profile | Stream copy only |

## Configuration

| Option | Default | Effect |
|---|---|---|
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |
| `pubdir` | `/srv/sreview/web/public` | Intermediate collection containing the preview. |
| `outputdir` | `/srv/sreview/output` | Output collection. |
| `output_subdirs` | `["event","room","date"]` | Path components below `outputdir`. |
| `accessmethods` | `{"input":"direct","intermediate":"direct","output":"direct"}` | Access methods for the collections. |
| `preview_exten` | `webm` | Extension of both the input preview and the output file. |

`output_subdirs` supports `eventid`, `event`, `event_output`, `room`, `date`,
and `year`. The output file is named after the talk's slug:

```text
<outputdir>/<output subdirectories>/<slug>.<preview_exten>
```

## Common failures

- **The input preview is missing.** Run `sreview-previews` first; the
  no-transcode path reads `main.<preview_exten>`, not `main.mkv`.
- **`preview_exten` does not match the preview file.** Check the actual
  preview extension and the configuration value.
- **The output collection cannot be written.** Check `outputdir`,
  `output_subdirs`, `accessmethods`, permissions, and free space.
- **Credits or metadata are missing.** That is expected: this path does not
  add them. Use [`sreview-transcode`](transcoding.md) if they are required.

## See also

- [Publish cut or injected files directly](../../how-to/publish-directly.md)
- [`sreview-notranscode`](../cli/sreview-notranscode.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-previews`](../cli/sreview-previews.md)
- [Transcoding](transcoding.md)
- [Previews](previews.md)
- [Files and collections](../files/index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 8: Transcoding and publishing](../../tutorial/08-transcoding-publishing.md)
