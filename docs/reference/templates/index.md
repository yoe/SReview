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

- `svg` (the default): SReview renders the template, then runs `inkscape` to
  produce a PNG. The resulting credit segment lasts five seconds.
- `synfig`: SReview renders the template, then runs `synfig` to produce
  frames. The segment length comes from the generated animation.

The preroll, postroll, and apology templates must use the same format and
should have the same nominal dimensions as the video. If the encoders cannot
concatenate the credit segments with the cut, the final transcode fails.

A static PNG configured through `postroll` can replace a postroll template.
It is used only when `postroll_template` is not set, and it also produces a
five-second segment.

`sreview-titles` renders the same credit templates for previews, writing
`pre.png`, `post.png`, and `sorry.png` or their video equivalents into the
intermediate collection. See [`sreview-titles`](../cli/sreview-titles.md).

## Metadata templates

`metadata_templates` maps a metadata tag name to a template string. SReview
renders each value with `$talk` and `$config`, then embeds the non-empty
results in the output container.

A template that raises an error or renders an empty string is omitted. The
default set covers title, event, speakers, track, date, recording location,
synopsis, subtitle, license, and URL. The `license` value comes from
`video_license`.

See [transcoding](../media-processing/transcoding.md) for the surrounding
metadata step.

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
- **A credit command fails.** Check that `inkscape` or `synfig` is installed
  and that `template_format` matches the template files. For old Inkscape,
  set `command_tune = { inkscape => "0.9" }`.
- **The final transcode fails while concatenating credits.** The credit
  segments do not match the cut's dimensions or encoding. Check the template
  size and `input_profile`.
- **A metadata tag is absent.** Its template rendered empty or raised an
  error; empty values are omitted deliberately.
- **A URL template cannot be downloaded.** Check the URL, redirects, and
  network access from the worker running the command.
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
