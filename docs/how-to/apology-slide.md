# Add an apology slide

**Goal:** insert an apology slide after the opening credits of a talk whose
recording has a known problem.

**Audience:** system administrators.

## When to use this

Use this when a recording has a gap, missing section, or other issue that
should be explained to viewers, but the talk is still publishable. The apology
text is stored on the talk and inserted during transcoding, after the opening
credits and before the main video.

For the general transcode and template model, see
[Transcoding](../reference/media-processing/transcoding.md) and
[Templates](../reference/templates/index.md).

## Prerequisites

- A working cut, preview, and transcode pipeline.
- `preroll_template` and `postroll_template` configured for the event. The
  apology is inserted between them.
- An apology template in the same format and nominal dimensions as the other
  slides.
- An apology note on the talk.

## Steps

### 1. Create the apology template

Create an SVG (Scalable Vector Graphics) template with the apology placeholder:

```xml
<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<svg xmlns="http://www.w3.org/2000/svg"
     width="1280" height="720" viewBox="0 0 1280 720" version="1.1">
  <rect width="1280" height="720" fill="#300000"/>
  <text x="640" y="300" fill="#ffffff"
        font-family="DejaVu Sans, sans-serif" font-size="42"
        text-anchor="middle">@TITLE@</text>
  <text x="640" y="380" fill="#ffcccc"
        font-family="DejaVu Sans, sans-serif" font-size="28"
        text-anchor="middle">@APOLOGY@</text>
</svg>
```

Use the same nominal size as the video and the other slides. SVG template
values are escaped for XML (Extensible Markup Language) before substitution.
The placeholder is `@APOLOGY@`; `@TITLE@`, `@SPEAKERS@`, `@ROOM@`, `@DATE@`,
and `@SUBTITLE@` are also available.

For long apology text, use an SVG text flow instead of a single `<text>`
element:

```xml
<flowRoot xml:space="preserve"
          style="font-size:28px;line-height:1.2;font-family:'DejaVu Sans';text-align:center;fill:#ffcccc">
  <flowRegion>
    <rect x="160" y="300" width="960" height="200"/>
  </flowRegion>
  <flowPara>@APOLOGY@</flowPara>
</flowRoot>
```

`flowRoot`, `flowRegion`, and `flowPara` provide automatic line wrapping.
This is an Inkscape extension based on an SVG text-flow draft; SReview renders
SVG credits through Inkscape, so it works here. The `flowRegion` rectangle is
the wrapping area, and `flowPara` holds the text. See
[Templates](../reference/templates/index.md) for the complete example.

### 2. Configure the template

Edit `/etc/sreview/config.pm`:

```perl
$template_format = 'svg';
$preroll_template = '/srv/sreview/title.svg';
$postroll_template = '/srv/sreview/title.svg';
$apology_template = '/srv/sreview/apology.svg';
```

`template_format` applies to all credit templates; SVG and Synfig cannot be
mixed in one installation. Make the files readable by `sreview`:

```bash
sudo chmod 644 /srv/sreview/title.svg /srv/sreview/apology.svg
```

If no `postroll_template` is configured, a static `postroll` PNG can be used
instead. The apology path still requires `apology_template` as soon as any
talk has an apology note.

### 3. Set the apology note

In the administrator overview, edit the talk and enter the apology text. The
note must be non-empty; an empty or null note skips the apology slide.

The text is stored on the talk and is inserted into the template when the talk
is transcoded. It is not shown on the review page as a separate slide.

### 4. Transcode the talk

If the talk has not reached transcoding yet, the normal dispatcher action will
produce the output. To redo an already processed talk, set it back to
`transcoding` through the overview and let the dispatcher run, or run the
command directly for a test:

```bash
sudo -u sreview sreview-transcode 1
```

The output files are overwritten for the configured `output_profiles`.

### 5. Confirm on the review or final-review page

Open the talk's review page (`/r/<nonce>`) or final-review page
(`/f/<nonce>`). When the apology note is non-empty, the page displays the
apology slide. You do not need to run `sreview-titles` just to see it; the
review page renders the slide on demand.

`sreview-cut` generates the stored `pre.png`, `post.png`, and `sorry.png`
when it runs. Use `sreview-titles` when you change a template or apology note
and want to refresh the stored images without re-cutting or transcoding:

```bash
sudo -u sreview sreview-titles
```

`sreview-titles` processes all talks in the configured event. It only handles
local SVG templates; URL templates and non-files are skipped. It does not
change talk state or progress. Restart `sreview-web` after changing the
template configuration so the review page sees the new template.

## Verify

The transcode log shows the apology segment in the concatenation list, for
example:

```text
file '/tmp/trans.../quickstart-talk-sorry.mkv'
```

Check the output duration. If the preroll and postroll are five seconds each
and the apology is five seconds, a 20-second main video produces a roughly
35-second output:

```bash
ffprobe -v error -show_entries format=duration \
  -of default=nw=1:nk=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.webm
```

Play the start of the output to confirm the apology text appears after the
opening credits.

## Roll back

Clear the talk's apology note and transcode it again to produce an output
without the slide. Remove `apology_template` from the configuration only after
no talk has an apology note; otherwise transcoding those talks fails.

Existing output files are overwritten. Keep a copy of the previous output if
you need to compare it.

## Notes

- The apology slide is inserted after the opening credits and before the main
  video.
- It is a transcode-time feature. Cutting and preview generation are not
  affected.
- The template is required as soon as any talk has a non-empty apology note.
- SVG and Synfig templates cannot be mixed; `template_format` selects one for
  all credit and apology slides.
- The apology text is XML-escaped for SVG templates.
- Tested on Debian 13 with SReview 0.11.1-1 using `title.svg` for the credits
  and a custom SVG apology template. The transcode log included
  `quickstart-talk-sorry.mkv` in the concat list, and the output duration was
  35.1 seconds for a 20-second main video with two five-second credits and a
  five-second apology. `sreview-titles` generated `pre.png`, `post.png`, and
  `sorry.png`, and the review `sorry` endpoint returned a PNG image after the
  web service reloaded the template configuration. Test output and templates
  were removed afterward.

## Related

- [Transcoding](../reference/media-processing/transcoding.md)
- [Templates](../reference/templates/index.md)
- [Cleanup and removal](../reference/media-processing/cleanup.md)
- [`sreview-titles`](../reference/cli/sreview-titles.md)
- [`sreview-transcode`](../reference/cli/sreview-transcode.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
- [Manage talk review states](manage-review-states.md)
