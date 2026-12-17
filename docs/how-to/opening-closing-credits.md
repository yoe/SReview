# Configure opening and closing credits

**Goal:** add opening and closing slides to every transcoded talk.

**Audience:** system administrators.

## When to use this

Use this when the event needs generated title and credit slides around each
talk. `sreview-transcode` requires an opening credit template and either a
closing credit template or a static closing image. A talk with an apology note
also needs an apology template; see [Add an apology slide](apology-slide.md).

If you do not want credits or a transcode at all, use
[`sreview-notranscode`](../reference/cli/sreview-notranscode.md) instead.

## Prerequisites

- A working cut and preview pipeline.
- `inkscape` on the host that runs `sreview-transcode` and
  `sreview-titles`.
- SVG template files readable by the `sreview` user, or HTTP(S) URLs for
  `sreview-transcode`. `sreview-titles` only reads local SVG files.
- The nominal dimensions of the recorded video.
- Permission to edit `/etc/sreview/config.pm` and re-transcode the talk.

## Steps

### 1. Create the templates

An SVG template needs the same nominal width and height as the video. The
following 1280×720 example uses the `@TITLE@`, `@SPEAKERS@`, and `@DATE@`
placeholders:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg"
     width="1280" height="720" viewBox="0 0 1280 720">
  <rect width="1280" height="720" fill="#101010"/>
  <text x="640" y="320" fill="#ffffff"
        font-family="DejaVu Sans, sans-serif" font-size="48"
        text-anchor="middle">@TITLE@</text>
  <text x="640" y="400" fill="#cccccc"
        font-family="DejaVu Sans, sans-serif" font-size="28"
        text-anchor="middle">@SPEAKERS@</text>
  <text x="640" y="460" fill="#cccccc"
        font-family="DejaVu Sans, sans-serif" font-size="24"
        text-anchor="middle">@DATE@</text>
</svg>
```

Replace the width, height, and `viewBox` with the video dimensions. A mismatch
can make the credit segment impossible to concatenate with the main cut.
SReview renders SVG credits through Inkscape.

The `@...@` placeholders are XML-escaped before substitution. They are a
legacy SVG feature. New templates can use the `$talk` object with
Mojo::Template syntax instead; for example `<%= $talk->title %>`. Both forms
are documented in the [template reference](../reference/templates/index.md).

!!! note "Inkscape text wrapping"

    The `<text>` elements in the example do not wrap. For long titles or
    speaker lists, use Inkscape's `flowRoot`, `flowRegion`, and `flowPara`
    elements. The `flowRegion` rectangle defines the wrapping area. SReview
    renders SVG credits through Inkscape, so this text-flow extension works.
    The [template reference](../reference/templates/index.md#svg-example) has
    a complete wrapped example.

For a static closing slide, create a PNG with the same dimensions as the
video. A static PNG is used only when no closing template is configured.

### 2. Set the templates

Edit `/etc/sreview/config.pm`:

```perl
$template_format = 'svg';

$preroll_template  = '/srv/sreview/credits/preroll.svg';
$postroll_template = '/srv/sreview/credits/postroll.svg';
```

For a static closing image instead of a closing template:

```perl
$template_format = 'svg';

$preroll_template = '/srv/sreview/credits/preroll.svg';
$postroll_template = undef;
$postroll = '/srv/sreview/credits/postroll.png';
```

`preroll_template` is required. `postroll_template` or `postroll` is
required. `template_format` applies to the preroll, postroll, and apology
templates together.

!!! warning "A closing credit is required"

    If neither `postroll_template` nor `postroll` is set, `sreview-transcode`
    exits with:

    ```text
    need postroll or postroll template!
    ```

    No output file is written, and the talk remains in `transcoding` with
    progress `running`.

If talks have apology notes, also configure `apology_template`; see
[Add an apology slide](apology-slide.md).

### 3. Preview the generated slides

Regenerate the credit images for the configured event:

```bash
sudo -u sreview sreview-titles
```

This writes `pre.png`, `post.png` when a closing template is configured, and
`sorry.png` when an apology template is configured, into each talk's
intermediate directory. `sreview-titles` only processes local SVG templates;
it skips unset and URL templates.

Check that the generated images have the expected dimensions. For a direct
intermediate collection:

```bash
file /srv/sreview/web/public/<nonce-path>/0/pre.png
file /srv/sreview/web/public/<nonce-path>/0/post.png
```

Do not edit these generated PNG files as a long-term fix.
`sreview-transcode` renders the templates again on every run and overwrites
them.

### 4. Transcode the talk

Set the talk back to `transcoding` through the overview, or run the command
directly:

```bash
sudo -u sreview sreview-transcode 1
```

An SVG template or a static PNG produces a five-second credit segment. The
final duration is therefore the cut duration plus the credit segments, plus
the apology segment when present.

## Verify

Check that the template previews exist and have the video's dimensions. Then
check the transcoded output. For a direct output collection:

```bash
ffprobe -v error -show_entries format=duration -of default=nw=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.webm
```

With the default SVG path, the output should be about ten seconds longer than
the cut. In the tested run, a 20-second cut produced a 30-second output with
the opening and closing slides.

If the transcode fails while concatenating the credits, compare the template
dimensions and the `input_profile` settings with the main cut; see
[Transcoding](../reference/media-processing/transcoding.md#credits-and-apology).

## Roll back

Restore the previous template settings and re-transcode the talk. The output
for each configured profile is overwritten. If you remove a profile from
`output_profiles`, SReview does not delete its old output file; remove that
file manually.

To omit generated credits entirely, use `sreview-notranscode`. To keep a
simple closing slide, use a static closing image instead of a closing
template. Keep the old template files until the new output has been reviewed.

## Notes

- `preroll_template` is required; `postroll_template` or `postroll` is
  required. A missing closing configuration makes `sreview-transcode` fail.
- The preroll, postroll, and apology templates must all use the same
  `template_format`. They should all match the video's nominal dimensions.
- The legacy `@NAME@` placeholders are SVG-only.
- `sreview-titles` always uses the SVG renderer and only reads local files. It
  is a preview helper; transcoding renders the templates again.
- If `input_profile` does not match the main cut, the credit segments may not
  concatenate. Set it explicitly when the encoder options cannot be detected
  reliably.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Add an apology slide](apology-slide.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [Templates](../reference/templates/index.md)
- [`sreview-transcode`](../reference/cli/sreview-transcode.md)
- [`sreview-titles`](../reference/cli/sreview-titles.md)
- [Use a custom output profile](custom-output-profile.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
