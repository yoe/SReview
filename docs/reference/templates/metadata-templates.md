# Metadata templates

**Audience:** administrators who want talk metadata embedded in the published
media files.

`metadata_templates` maps metadata tag names to [Mojo::Template](index.md)
strings. [`sreview-transcode`](../cli/sreview-transcode.md) renders them for
each talk and passes the results to ffmpeg as container metadata.

Metadata is added only by `sreview-transcode`. The no-transcode path copies
the preview without adding metadata, and preview files do not carry these
tags.

## How rendering works

[`SReview::Talk::get_metadata`](../../developer/internal-api/talk/#get_metadata)
renders every entry with:

- `$talk`: the talk object;
- `$config`: the configuration object.

Each value is rendered once per talk, before the output-profile loop, so every
output profile receives the same metadata. A template that raises an error or
renders an empty string is silently omitted.

The rendered values are passed to ffmpeg as `-metadata key=value`. Whether a
tag survives depends on the output container, not on SReview.

## Default templates

The default map is:

| Tag | Default template |
|---|---|
| `title` | `$talk->title` |
| `event` | `$config->get("event")` |
| `speakers` | `$talk->speakers` |
| `track` | `$talk->track_name` |
| `date` | `$talk->date` |
| `recording_location` | `$talk->room` |
| `synopsis` | `$talk->description` |
| `subtitle` | `$talk->subtitle` |
| `license` | `$config->get("video_license")` |
| `url` | `$talk->eventurl` |

Each default is a Mojo expression using escaped output. The stored default
also ends with a backslash so that Mojo::Template does not append a newline
to the metadata value.

!!! warning "Keep the trailing backslash"

    Mojo::Template appends a newline unless the template ends with a
    backslash. In a single-quoted Perl configuration string, write that as
    `\\` so it does not escape the closing quote:

    ```perl
    $metadata_templates = {
        title => '<%= $talk->title %>\\',
    };
    ```

    Without it, the tag value can contain a trailing newline. In JSON or an
    environment variable, use the JSON escape for a literal backslash.

## Container support

Metadata support is an ffmpeg and container property:

- WebM/Matroska stores arbitrary tag names. ffprobe displays them in upper
  case, for example `EVENT`, `SPEAKERS`, and `RECORDING_LOCATION`.
- MP4 and MOV store a limited set of standard tags. Arbitrary keys such as
  `event`, `speakers`, `track`, or `recording_location` are typically
  dropped. A test with H.264/AAC MP4 kept `title`, `date`, and `synopsis`.

If the full set of tags matters, use a WebM or Matroska output profile. Check
the result with `ffprobe -show_entries format_tags`.

## Customizing the map

Setting `metadata_templates` replaces the complete default map; it is not
merged key by key. Include every tag you want to keep.

```perl
$metadata_templates = {
    title     => '<%= $talk->title %>\\',
    event     => '<%= $config->get("event") %>\\',
    speakers  => '<%= $talk->speakers %>\\',
    date      => '<%= $talk->date %>\\',
    comment   => 'Recorded in <%== $talk->room %>\\',
};
```

This map drops `track`, `recording_location`, `synopsis`, `subtitle`,
`license`, and `url`, and adds `comment`.

A tag whose template renders empty is omitted. For example, the default
`license` tag disappears when `video_license` is unset, and `track` disappears
when the talk has no track.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `metadata_templates` | the ten-tag map above | Tag name to Mojo template. Replaces the default map when set. |
| `video_license` | _unset_ | Value used by the default `license` template. |

See the [configuration reference](../configuration/all-options.md) for the
full set of options.

## Common failures

- **A tag is missing from the output.** The template rendered empty, raised
  an error, or the container does not support the tag. Check with `ffprobe`.
- **A tag value has a trailing newline.** Add the trailing `\\` to the
  template.
- **Most tags are missing from an MP4.** MP4 supports only a limited set of
  standard tags. Use WebM/Matroska for arbitrary keys.
- **Configuring one tag removed the others.** `metadata_templates` replaces
  the whole map. Re-add the defaults you want.
- **Metadata is missing entirely.** The no-transcode path does not add
  metadata. Use `sreview-transcode`.
- **A template error is invisible.** Template failures are caught and the
  tag is dropped. Render the template separately to check it.

## See also

- [`sreview-transcode`](../cli/sreview-transcode.md)
- [Templates overview](index.md)
- [Transcoding](../media-processing/transcoding.md)
- [No-transcode output](../media-processing/notranscode.md)
- [Configuration options](../configuration/all-options.md)
- [Mojo::Template](https://metacpan.org/pod/Mojo%3A%3ATemplate)
