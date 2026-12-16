# No-transcode output

**Audience:** administrators who publish review-approved videos without
re-encoding them or adding credits.

`sreview-notranscode` is an alternative to [`sreview-transcode`](transcoding.md)
for the `transcoding` state. It copies the approved cut's `main.mkv` to the
output collection with stream copy, using the same output layout as the normal
transcode path. It does not create credits, add metadata, or encode the
configured output profiles.

## What it does

For the talk:

1. Set progress to `running`.
2. Read `main.mkv` from the intermediate collection. This is the cut output
   produced by [`sreview-cut`](cutting.md), or by injection.
3. Stream-copy the video and audio into the output collection.
4. Write it as `<output-subdirs>/<slug>.<preview_exten>`.
5. Set progress to `done`.

It does not change the talk state; the dispatcher advances the talk
according to `state_actions`.

!!! bug "The no-transcode path copies the preview"

    `sreview-notranscode` currently reads `main.<preview_exten>` instead of
    the cut's `main.mkv`. If `sreview-previews` had to transcode the cut to
    the low-quality preview profile, the published file is lower quality than
    the cut source.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/37)

## When to use it

Use the no-transcode path when SReview is mainly an upload and review system
for injected or already-final videos, and when credits and a high-quality
output transcode are not needed. Configure the `transcoding` state action to
call `sreview-notranscode` instead of `sreview-transcode`.

It is a good fit when:

- injection is the only expected input format, so the recording arrives
  through `sreview-inject` or `/i/<nonce>` and the cut output is good enough
  to publish;
- review is automated with
  [`sreview-autoreview`](../cli/sreview-autoreview.md) and the output method
  is mostly copy-based, so publishing the cut avoids a second full transcode.

The path requires the cut's `main.mkv` and a compatible output container. It
does not publish the preview.

## Differences from sreview-transcode

| | `sreview-transcode` | `sreview-notranscode` |
|---|---|---|
| Input | Cut `main.mkv` plus credits and apology | Cut `main.mkv` |
| Credits | Preroll, postroll, and apology | None |
| Metadata | Embedded from `metadata_templates` | Not added |
| Output profiles | Encoded from `output_profiles` | Stream copy of the cut |
| Output extension | Each output profile's extension | `preview_exten` |
| Credit configuration | `preroll_template` and `postroll_template` or `postroll` required | Not used |
| Encoding | Re-encodes as needed for each profile | Stream copy only |

## Configuration

| Option | Default | Effect |
|---|---|---|
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |
| `pubdir` | `/srv/sreview/web/public` | Intermediate collection containing `main.mkv`. |
| `outputdir` | `/srv/sreview/output` | Output collection. |
| `output_subdirs` | `["event","room","date"]` | Path components below `outputdir`. |
| `accessmethods` | `{"input":"direct","intermediate":"direct","output":"direct"}` | Access methods for the collections. |
| `preview_exten` | `webm` | Output container extension; also the preview extension used by `sreview-previews`. |

`output_subdirs` supports `eventid`, `event`, `event_output`, `room`, `date`,
and `year`. The output file is named after the talk's slug:

```text
<outputdir>/<output subdirectories>/<slug>.<preview_exten>
```

The cut's codecs must be compatible with the `preview_exten` container. For
example, an h264/AAC cut needs `preview_exten = 'mp4'`; a VP8 or VP9 cut with
Vorbis or Opus can use `webm`.

## Common failures

- **`main.mkv` is missing.** Run `sreview-cut` or complete the injection; the
  no-transcode path reads the cut output, not the preview.
- **The cut codecs are incompatible with the container.** Set
  `preview_exten` to a container that supports the cut, such as `mp4` for
  h264/AAC or `webm` for VP8/VP9 with Vorbis or Opus.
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
