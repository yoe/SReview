# Transcoding

**Audience:** administrators and operators who need to understand how the
approved cut becomes the published video.

`sreview-transcode` runs while a talk is in the `transcoding` state. It
builds the final video from the cut output, adds opening and closing credits
(and an apology slide when needed), transcodes to the configured output
profiles, and writes the result to the output collection.

## What it does

1. Load the talk and the cut output from the intermediate collection.
2. Render the preroll template and, if configured, the postroll template.
   A static PNG postroll may be used instead of a template.
3. If the talk has an apology note, render the apology template and create
   the apology segment.
4. Convert the credit segments to short videos that can be concatenated with
   the main cut.
5. Concatenate preroll, apology (if any), main, and postroll.
6. Transcode the concatenated video once for each configured output profile.
7. Add embedded metadata from `metadata_templates`.
8. Write `<output-subdirs>/<slug>.<extension>` to the output collection.

The command sets progress `running` at the start and `done` on success. It
does not change the talk state; the dispatcher advances the talk according to
`state_actions`. The normal state order continues to `fixuping` and then
`uploading`; configure an action for `fixuping` (for example `sreview-skip`)
if you do not use fixups.

## Credits and apology

- `preroll_template` is required. It is an SVG or Synfig template for the
  opening credits.
- `postroll_template` or `postroll` is required. Use a template for generated
  closing credits, or a static PNG file.
- `apology_template` is required when a talk has a non-empty apology note.
  The apology slide is inserted after the opening credits.
- `template_format` selects `svg` or `synfig`. The preroll, postroll, and
  apology templates must all use the same format.

SVG templates and a static PNG postroll produce five-second credit segments.
A Synfig template produces a segment whose length comes from the generated
template animation. SVG templates can use the placeholders
`@SPEAKERS@`, `@ROOM@`, `@TITLE@`, `@SUBTITLE@`, `@DATE@`, and `@APOLOGY@`.
Both SVG and Synfig templates can use the Mojo template variable `$talk`.
Synfig templates do not support the placeholders. The full template syntax is in the
[`sreview-transcode` reference](../cli/sreview-transcode.md).

!!! note "Generated credits are recreated"

    [`sreview-titles`](../cli/sreview-titles.md) can generate title images,
    but `sreview-transcode` renders the credit templates again on every run.
    It cannot know whether the talk metadata in the database changed since
    the last title generation, so it recreates the credits unconditionally.
    Manual edits to generated title output are lost; fix the template
    instead.

## Profiles and encoding

`output_profiles` lists the profiles to produce. The default is `webm`.
Each profile contributes one output file, named with the profile's extension.
`extra_profiles` supplies custom profile definitions.

`video_multi_profiles` controls multi-pass encoding per profile. Profiles not
listed default to multi-pass enabled. Multi-pass encoding leaves a multipass
log beside the output file when the output collection uses the `direct`
access method. Other access methods do not store the log in the collection.

`input_profile` is used for the preroll, postroll, and apology videos so they
can be concatenated with the main cut. It must match the encoding of the main
cut; otherwise the credit videos may not concatenate correctly. If it is
unset, the main cut file is used as the reference profile. The same caveat
applies as for AccurateCut in [cutting](cutting.md).

!!! warning "Keep input_profile aligned with the main cut"

    If `input_profile` does not match the main cut's encoder settings, the
    generated preroll, postroll, or apology video may not concatenate
    correctly with the main video. Set it explicitly when the input codec has
    options that cannot be detected reliably.

## Output layout

`output_subdirs` selects the path components below `outputdir`. The supported
fields are `eventid`, `event`, `event_output`, `room`, `date`, and `year`.
The output file is named after the talk slug plus the profile extension:

```text
<outputdir>/<output subdirectories>/<slug>.<extension>
```

The output collection is selected by the `output` entry in `accessmethods`.
The intermediate cut files are read from `pubdir`; the output files are
written to `outputdir`.

## Metadata

`metadata_templates` is a hash of metadata tag names to templates. The
templates receive `$talk` and `$config`. A template that fails or renders an
empty value is omitted from the metadata set. The resulting metadata is
embedded in each output file.

## Progress

`current_step` and `total_steps` count the credit segments, the apology
segment when present, and each output profile. The `perc` field is updated
from the transcoding progress. These fields describe progress within the
`transcoding` state; they do not change the talk state.

## Common failures

- **The command dies because no postroll is configured.** Set
  `postroll_template` or `postroll`.
- **The command dies because a talk has an apology note but no apology
  template.** Set `apology_template` or remove the apology note.
- **The template format is wrong.** Check `template_format` and make sure all
  configured templates use SVG or all use Synfig.
- **The main cut is missing.** `sreview-transcode` needs
  `<relative>/main.mkv` from `sreview-cut`.
- **A profile cannot be resolved.** Check `output_profiles`,
  `input_profile`, and `extra_profiles`.
- **The credit videos do not concatenate with the main video.** Check that
  `input_profile` matches the main cut encoding.
- **The output collection cannot be written.** Check `outputdir`,
  `output_subdirs`, `accessmethods`, permissions, and free space.
- **A metadata value is missing.** A failed or empty `metadata_templates`
  result is omitted from the output metadata.
- **A credit title is wrong for one talk.** Fix the template.
  `sreview-transcode` regenerates credits from the template and overwrites
  manual edits to the generated title output.
- **The transcode pipe fails.** `sreview-transcode` exits with an error and
  does not update the talk's state. The database is not updated, so progress
  remains `running`; inspect the script output and existing progress fields.

## See also

- [Recover from a failed transcode](../../how-to/recover-failed-transcode.md)
- [Configure opening and closing credits](../../how-to/opening-closing-credits.md)
- [Add an apology slide](../../how-to/apology-slide.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-notranscode`](../cli/sreview-notranscode.md)
- [Cutting](cutting.md)
- [Previews](previews.md)
- [Media processing overview](index.md)
- [Files and collections](../files/index.md)
- [Configuration options](../configuration/all-options.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 8: Transcoding and publishing](../../tutorial/08-transcoding-publishing.md)
