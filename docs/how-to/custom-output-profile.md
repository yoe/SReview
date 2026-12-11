# Use a custom output profile

**Goal:** add an extra output file with settings that the built-in SReview
profiles do not provide.

**Audience:** system administrators.

## When to use this

Use this when an event needs another archive format, a different bitrate, or a
second output with its own extension. SReview writes one output file per entry
in `output_profiles`. The profile names, codecs, containers, and settings come
from [Media::Convert](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset%3A%3AProfileFactory).

For the complete profile and option reference, see
[Encoding profiles](../reference/media-processing/profiles.md).

## Prerequisites

- A working cut, preview, and transcode pipeline.
- The parent profile and settings you want to use.
- Distinct extensions for profiles that produce separate files.
- Permission to edit `/etc/sreview/config.pm` and re-run transcoding.

## Steps

### 1. Define the profile

Add a second output profile and an `extra_profiles` entry in
`/etc/sreview/config.pm`:

```perl
$output_profiles = ['webm', 'archivevp9'];

$extra_profiles = {
    archivevp9 => {
        parent   => 'vp9',
        settings => {
            exten        => 'archive.webm',
            videobitrate => '1500k',
        },
    },
};
```

`parent` is a profile name from Media::Convert. `exten` sets the filename
extension for this profile; without it, the parent's extension is used.
`settings` overrides attributes accepted by the parent profile.

Choose distinct extensions when both profiles should produce files. If two
profiles resolve to the same extension, the later one overwrites the earlier
output.

### 2. Re-transcode the talk

If the talk has already been processed, set it back to `transcoding` through
the overview and let the dispatcher run, or run the command directly for a
test:

```bash
sudo -u sreview sreview-transcode 1
```

The command writes one file per configured profile.

### 3. Extend Media::Convert with a profile class

An `extra_profiles` entry is enough for one installation. For a reusable
profile, define a new profile class in Media::Convert. SReview passes the
profile name to Media::Convert's profile factory; it needs no SReview code
change.

A profile class can also be more intelligent than a fixed override. It has
access to a reference `Media::Convert::Asset` object for the source file, so
it can make different decisions for different inputs, such as choosing a
bitrate, codec, or scaling based on the source resolution or codec. This is
rarely necessary, but it is useful when source files vary significantly.

See the **Creating new profiles** section of the
[Media::Convert::Asset::ProfileFactory](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset%3A%3AProfileFactory#creating-new-profiles)
documentation for the class API.

## Verify

Check the output files:

```bash
sudo find /srv/sreview/output -type f | sort
ffprobe -v error -show_entries format=format_name:stream=codec_name \
  -of default=nw=1 \
  /srv/sreview/output/testevent/main/2026-06-01/quickstart-talk.archive.webm
```

The configured profiles should each produce one file with the expected
extension and codec. In the tested example, `webm` produced VP9/Opus WebM and
`archivevp9` produced a second WebM file with the `archive.webm` extension.

## Roll back

Remove the custom name from `output_profiles` and remove its `extra_profiles`
entry, then transcode again. SReview overwrites the profiles it still
produces, but it does not delete files from profiles you removed. Delete
those files manually if they are no longer wanted.

## Notes

- `output_profiles` controls output files only. Preview generation always
  uses the fixed `vp8_lq` profile unless overridden through `extra_profiles`.
- Credits use `input_profile`, or the main cut when it is unset. Keep the
  credit encoding compatible with the cut so the final concat succeeds.
- `extra_profiles` is passed to every profile lookup, including previews and
  credit rendering.
- The parent profile and settings must be supported by the installed
  Media::Convert and ffmpeg.
- Tested on Debian 13 with SReview 0.11.1-1 using `webm` plus an
  `archivevp9` profile derived from `vp9` with `exten = archive.webm` and
  `videobitrate = 1500k`. The transcode produced both files, and `ffprobe`
  reported VP9 video and Opus audio in the custom output. Test output and
  configuration were removed afterward.

## Related

- [Encoding profiles](../reference/media-processing/profiles.md)
- [Transcoding](../reference/media-processing/transcoding.md)
- [`sreview-transcode`](../reference/cli/sreview-transcode.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
- [Media::Convert::Asset::ProfileFactory](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset%3A%3AProfileFactory)
