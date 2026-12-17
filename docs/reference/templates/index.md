# Templates

**Audience:** administrators and template authors who customize credits,
metadata, email, or commands.

SReview renders several kinds of text with
[Mojo::Template](https://metacpan.org/pod/Mojo%3A%3ATemplate). The same template
syntax is used everywhere, but the available variables and the source of the
template differ by context. Credit and metadata templates go through
[`SReview::Template`](../../developer/internal-api/template/), which wraps
Mojo::Template and adds the talk object.

## Mojo::Template syntax

SReview renders with named variables enabled, so a template can use:

| Syntax | Meaning |
|---|---|
| `<%= $expr %>` | Insert the expression, XML-escaped. |
| `<%== $expr %>` | Insert the expression without escaping. |
| `<% code %>` | Run Perl code. |
| `% code` | Run a Perl code line. |
| `<%# comment %>` | Comment. |

The full syntax, including loops, conditionals, whitespace control, and
escaping behaviour, is documented in
[Mojo::Template](https://metacpan.org/pod/Mojo%3A%3ATemplate).

Use `<%==` only when the value is already safe for the destination. Talk
titles and speaker names can contain characters that must be escaped in SVG,
XML, HTML, or shell contexts.

SReview's own examples use the raw form `<%== $value %>` because the template
author controls the surrounding markup.

## Legacy placeholders

SVG credit templates also support the older search-and-replace placeholders:

| Placeholder | Value |
|---|---|
| `@SPEAKERS@` | `$talk->speakers` |
| `@ROOM@` | `$talk->room` |
| `@TITLE@` | `$talk->title` |
| `@SUBTITLE@` | `$talk->subtitle` |
| `@DATE@` | `$talk->date` |
| `@APOLOGY@` | `$talk->apology` |

These values are XML-escaped before replacement. The placeholders are
deprecated; use the `$talk` object and Mojo syntax in new templates.

The placeholders are an SVG-only feature. Synfig templates are rendered with
Mojo::Template only, so use `$talk` there.

## Where templates are used

| Context | Variables | Configuration |
|---|---|---|
| SVG credits | `$talk`, legacy SVG placeholders | `preroll_template`, `postroll_template`, `apology_template` |
| Synfig credits | `$talk` | Same as SVG, with `template_format = synfig` |
| Metadata | `$talk`, `$config` | `metadata_templates` |
| Email body | `$title`, `$url`, `$overview`, `$talk` | `*_email_template`, or `email_template` |
| Email subject | `$title` | `*_email_subject` |
| Notification and announcement commands | `$title`, `$url`, `$overview`, `$talk` | `notify_commands`, `announce_commands`, `notify_final_commands` |
| Transcription command | `$input_filename`, `$output_dir` | `transcribe_command` |
| Upload, sync, and remove actions | `$file`, `$relative_file`, `$base`, `$talk` | `upload_actions`, `sync_actions`, `remove_actions` |
| Dispatcher state actions | `$talkid`, `$room`, `$length`, `$output_dir` | `state_actions` |

The notification contexts are described with
[`sreview-notify`](../cli/sreview-notify.md). Upload and action templates are
described with [upload and publishing](../media-processing/upload.md).

## Template sources

Credit and email templates can be a local file path or an `http://` or
`https://` URL. SReview downloads URL templates before rendering them.

Metadata, command, action, and state templates are inline strings in the
configuration. They are not file paths.

## Credit templates

`template_format` selects how credit templates are rendered:

- `svg` (the default): SReview renders the template, writes a temporary SVG
  below `workdir`, and runs `inkscape` to produce a PNG. The resulting credit
  segment lasts five seconds. Templates may be local files or HTTP(S) URLs.
- `synfig`: SReview renders the template, then runs `synfig` to produce
  frames. The segment length comes from the generated animation. The `$talk`
  object is available, but the legacy placeholders are not replaced.

The preroll, postroll, and apology templates must use the same format and
should have the same nominal dimensions as the video. If the encoders cannot
concatenate the credit segments with the cut, the final transcode fails.

A static PNG configured through `postroll` can replace a postroll template.
It is used only when `postroll_template` is not set, and it also produces a
five-second segment.

`sreview-titles` writes `pre.png`, `post.png`, and `sorry.png` into each
talk's intermediate directory for preview. It only processes SVG templates
that are local files: it skips unset templates, URLs, and non-files, and it
always uses the SVG renderer regardless of `template_format`. See
[`sreview-titles`](../cli/sreview-titles.md). For a task-oriented setup, see
[Configure opening and closing credits](../../how-to/opening-closing-credits.md).

### SVG example

```xml
<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg"
     width="1280" height="720" viewBox="0 0 1280 720">
  <rect width="1280" height="720" fill="#101010"/>
  <flowRoot xml:space="preserve"
            style="font-style:normal;font-weight:normal;font-size:48px;line-height:1.2;font-family:'DejaVu Sans';text-align:center;fill:#ffffff">
    <flowRegion>
      <rect x="80" y="220" width="1120" height="200"/>
    </flowRegion>
    <flowPara>@TITLE@</flowPara>
  </flowRoot>
  <flowRoot xml:space="preserve"
            style="font-style:normal;font-weight:normal;font-size:28px;line-height:1.2;font-family:'DejaVu Sans';text-align:center;fill:#cccccc">
    <flowRegion>
      <rect x="80" y="460" width="1120" height="120"/>
    </flowRegion>
    <flowPara>@SPEAKERS@</flowPara>
  </flowRoot>
  <text x="640" y="620" fill="#cccccc" font-family="DejaVu Sans, sans-serif"
        font-size="24" text-anchor="middle">@DATE@</text>
</svg>
```

The `flowRoot`, `flowRegion`, and `flowPara` elements provide automatic
line wrapping. This is an Inkscape extension based on a text-flow feature
from an SVG 1.2 draft that was never implemented by other renderers. SReview
renders SVG credits through Inkscape, so it works here. The `flowRegion`
rectangle is the wrapping area; `flowPara` holds the text.

Set the SVG's nominal width and height to the video size. For a 1280×720
recording, use a 1280×720 `viewBox` with matching `width` and `height`.
Scaling a credit to a different size during transcoding can make the segment
impossible to concatenate.

### Synfig templates

Set `template_format = synfig` to use Synfig Studio projects (`.sif`) for the
preroll, postroll, and apology credits. SReview renders the project with
Mojo::Template, writes a temporary `.sif` below `workdir`, and runs
`synfig -o <output> <project.sif>`.

Synfig produces a numbered PNG frame sequence rather than a single image.
SReview uses that sequence as an animation with looping disabled, so the
credit segment lasts as long as the animation instead of the fixed five
seconds used for SVG.

Only the `$talk` object is available for substitution. The legacy `@NAME@`
placeholders are SVG-only and are not replaced in Synfig projects.

Synfig projects can be local files or HTTP(S) URLs when rendered by
`sreview-transcode`. `sreview-titles` does not render Synfig projects; it
only produces SVG-based preview images.

Keep the project's canvas dimensions equal to the video dimensions, for the
same concatenation reasons as SVG.

The example below includes a small orange circle that moves across the bottom
of the canvas over the five seconds, so the project is visibly animated
rather than a still image.

??? example "Minimal Synfig credit template"

    ```xml
    <?xml version="1.0" encoding="UTF-8"?>
    <canvas version="0.1" width="1280" height="720"
            xres="3200.000000" yres="3200.000000"
            view-box="-4.000000 2.250000 4.000000 -2.250000"
            antialias="1" fps="24.000" begin-time="0f" end-time="5s"
            bgcolor="0.000000 0.000000 0.000000 1.000000">
      <name>SReview credit</name>
      <layer type="SolidColor" active="true" version="0.1">
        <param name="z_depth"><real value="0.0000000000"/></param>
        <param name="amount"><real value="1.0000000000"/></param>
        <param name="blend_method"><integer value="1"/></param>
        <param name="color">
          <color><r>0.000000</r><g>0.000000</g><b>0.000000</b><a>1.000000</a></color>
        </param>
      </layer>
      <layer type="text" active="true" version="0.2">
        <param name="z_depth"><real value="0.0000000000"/></param>
        <param name="amount"><real value="1.0000000000"/></param>
        <param name="blend_method"><integer value="0"/></param>
        <param name="text"><string><%= $talk->title %></string></param>
        <param name="color">
          <color><r>1.000000</r><g>1.000000</g><b>1.000000</b><a>1.000000</a></color>
        </param>
        <param name="family"><string>DejaVu Sans</string></param>
        <param name="style"><integer value="0"/></param>
        <param name="weight"><integer value="400"/></param>
        <param name="compress"><real value="1.0000000000"/></param>
        <param name="vcompress"><real value="1.0000000000"/></param>
        <param name="size"><vector><x>0.3000000000</x><y>0.3000000000</y></vector></param>
        <param name="orient"><vector><x>0.5000000000</x><y>0.5000000000</y></vector></param>
        <param name="pos"><vector><x>0.0000000000</x><y>0.5000000000</y></vector></param>
        <param name="use_kerning"><bool value="true"/></param>
        <param name="grid_fit"><bool value="false"/></param>
      </layer>
      <layer type="text" active="true" version="0.2">
        <param name="z_depth"><real value="0.0000000000"/></param>
        <param name="amount"><real value="1.0000000000"/></param>
        <param name="blend_method"><integer value="0"/></param>
        <param name="text"><string><%= $talk->speakers %></string></param>
        <param name="color">
          <color><r>0.800000</r><g>0.800000</g><b>0.800000</b><a>1.000000</a></color>
        </param>
        <param name="family"><string>DejaVu Sans</string></param>
        <param name="style"><integer value="0"/></param>
        <param name="weight"><integer value="400"/></param>
        <param name="compress"><real value="1.0000000000"/></param>
        <param name="vcompress"><real value="1.0000000000"/></param>
        <param name="size"><vector><x>0.1800000000</x><y>0.1800000000</y></vector></param>
        <param name="orient"><vector><x>0.5000000000</x><y>0.5000000000</y></vector></param>
        <param name="pos"><vector><x>0.0000000000</x><y>-0.2000000000</y></vector></param>
        <param name="use_kerning"><bool value="true"/></param>
        <param name="grid_fit"><bool value="false"/></param>
      </layer>
      <layer type="text" active="true" version="0.2">
        <param name="z_depth"><real value="0.0000000000"/></param>
        <param name="amount"><real value="1.0000000000"/></param>
        <param name="blend_method"><integer value="0"/></param>
        <param name="text"><string><%= $talk->date %></string></param>
        <param name="color">
          <color><r>0.800000</r><g>0.800000</g><b>0.800000</b><a>1.000000</a></color>
        </param>
        <param name="family"><string>DejaVu Sans</string></param>
        <param name="style"><integer value="0"/></param>
        <param name="weight"><integer value="400"/></param>
        <param name="compress"><real value="1.0000000000"/></param>
        <param name="vcompress"><real value="1.0000000000"/></param>
        <param name="size"><vector><x>0.1500000000</x><y>0.1500000000</y></vector></param>
        <param name="orient"><vector><x>0.5000000000</x><y>0.5000000000</y></vector></param>
        <param name="pos"><vector><x>0.0000000000</x><y>-0.7000000000</y></vector></param>
        <param name="use_kerning"><bool value="true"/></param>
        <param name="grid_fit"><bool value="false"/></param>
      </layer>
      <layer type="circle" active="true" version="0.1">
        <param name="z_depth"><real value="0.0000000000"/></param>
        <param name="amount"><real value="1.0000000000"/></param>
        <param name="blend_method"><integer value="0"/></param>
        <param name="color">
          <color><r>1.000000</r><g>0.500000</g><b>0.000000</b><a>1.000000</a></color>
        </param>
        <param name="radius"><real value="0.1200000000"/></param>
        <param name="feather"><real value="0.0000000000"/></param>
        <param name="pos">
          <animated type="vector">
            <waypoint time="0f">
              <vector><x>-3.5000000000</x><y>-1.8000000000</y></vector>
            </waypoint>
            <waypoint time="5s">
              <vector><x>3.5000000000</x><y>-1.8000000000</y></vector>
            </waypoint>
          </animated>
        </param>
        <param name="invert"><bool value="false"/></param>
        <param name="falloff"><integer value="2"/></param>
      </layer>
    </canvas>
    ```

## Metadata templates

`metadata_templates` maps a metadata tag name to a template string. SReview
renders each value with `$talk` and `$config`, then embeds the non-empty
results in the output container.

A template that raises an error or renders an empty string is omitted. The
default set covers title, event, speakers, track, date, recording location,
synopsis, subtitle, license, and URL. The `license` value comes from
`video_license`.

See [transcoding](../media-processing/transcoding.md) for the surrounding
metadata step, and [metadata templates](metadata-templates.md) for the
default tag map, container support, and customization.

## Transcription command

`transcribe_command` is rendered with `$input_filename` and `$output_dir`.
The rendered result is passed to the shell as one command; it must write
`<basename>.vtt` in `$output_dir`. See
[transcription](../media-processing/transcription.md).

## Email and command templates

Email bodies, email subjects, and notification commands are rendered by
[`sreview-notify`](../cli/sreview-notify.md). The body receives the full set
of variables; the subject receives only `$title`. Command components are
rendered individually and executed without a shell, so they are not subject
to shell quoting or expansion.

See [email templates](email-templates.md) for the notification types,
recipient rules, threading, and configuration.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `template_format` | `svg` | Credit template format: `svg` or `synfig`. |
| `preroll_template` | _unset_ | Opening credit template. Required for transcoding. |
| `postroll_template` | _unset_ | Closing credit template. |
| `postroll` | _unset_ | Static PNG closing credit, used when no postroll template is set. |
| `apology_template` | _unset_ | Apology slide template, required when a talk has an apology note. |
| `metadata_templates` | see the configuration list | Metadata tag templates. |
| `transcribe_command` | _unset_ | Speech-to-text command template, rendered with `$input_filename` and `$output_dir`. |
| `command_tune` | `{}` | Tool-specific tuning; set `inkscape = "0.9"` for old Inkscape. |
| `workdir` | `$TMPDIR` or `/tmp` | Temporary files for template rendering. |
| `*_email_template`, `*_email_subject` | _unset_ | Email body and subject templates. |
| `*_commands`, `*_actions`, `state_actions` | see the configuration list | Inline command and action templates. |

## Common failures

- **A template renders the wrong text or leaves a tag visible.** Check
  `<%=` versus `<%==`, and whether the context supports the variable. Synfig
  does not replace `@NAME@` placeholders.
- **`inkscape` is missing or fails.** Install Inkscape on the host that runs
  transcoding or `sreview-titles`, and check the command output.
- **Old Inkscape uses unsupported options.** Set
  `command_tune = { inkscape => "0.9" }`.
- **A credit command fails.** Check that `inkscape` or `synfig` is installed
  and that `template_format` matches the template files.
- **The final transcode fails while concatenating credits.** The credit
  segments do not match the cut's dimensions or encoding. Check the template
  size and `input_profile`.
- **A metadata tag is absent.** Its template rendered empty or raised an
  error; empty values are omitted deliberately.
- **A URL template cannot be downloaded.** Check the URL, redirects, and
  network access from the worker running the command. `sreview-titles` does
  not download URL templates at all.
- **A Synfig credit has no preview image.** `sreview-titles` only renders SVG
  templates. Run `sreview-transcode` to exercise the Synfig path.
- **An email body is missing.** Check the prefix-specific template and the
  shared `email_template` fallback.
- **A command template produces unexpected arguments.** Each component is
  rendered separately and run without a shell.

## See also

- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-titles`](../cli/sreview-titles.md)
- [`sreview-notify`](../cli/sreview-notify.md)
- [Transcoding](../media-processing/transcoding.md)
- [Upload and publishing](../media-processing/upload.md)
- [State machine](../state-machine.md)
- [Configuration options](../configuration/all-options.md)
- [Mojo::Template](https://metacpan.org/pod/Mojo%3A%3ATemplate)
