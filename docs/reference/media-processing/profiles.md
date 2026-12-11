# Encoding profiles

**Audience:** administrators who choose output formats or define custom
encodes.

SReview does not define encoding profiles. It uses profiles from
[Media::Convert](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset%3A%3AProfileFactory):
a profile is a named set of codec, container, bitrate, quality, and
pixel-format settings. SReview decides which profiles to use and where their
output goes; the profile names, their encoding settings, and the built-in
profiles themselves are defined by Media::Convert.

For the available profiles and the attributes a profile or custom setting can
override, see the
[Media::Convert::Asset::ProfileFactory](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset%3A%3AProfileFactory)
and [Media::Convert::Asset](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset)
documentation.

## What SReview configures

| Option | Used by | Purpose |
|---|---|---|
| `output_profiles` | `sreview-transcode` | One output file per configured profile name. |
| `input_profile` | `sreview-transcode`, `sreview-inject` | Reference profile for credits and for transcode-on-injection. |
| `extra_profiles` | All profile lookups | Ad-hoc profile definitions and overrides, passed to Media::Convert. |
| `video_multi_profiles` | `sreview-transcode` | Per-profile two-pass encoding toggle. |
| `video_license` | Metadata templates | Value for the `license` metadata tag. |

Profile names are resolved by Media::Convert. SReview passes the name, the
input asset, and `extra_profiles` to
`Media::Convert::Asset::ProfileFactory->create`.

## Where profiles are resolved

| Command or stage | Profile names |
|---|---|
| `sreview-transcode` output | Each name in `output_profiles`. |
| `sreview-transcode` credits | `input_profile`, or the main cut when it is unset. |
| `sreview-inject` transcode path | `input_profile`. |
| `sreview-previews` transcode path | The fixed `vp8_lq` profile. |
| `sreview-notranscode` | None; it uses stream copy. |

The fixed `vp8_lq` preview profile is an SReview choice. `extra_profiles` is
still passed to the preview lookup, so an entry with that name overrides it.

## Output files and extensions

Each entry in `output_profiles` produces one file. SReview takes the extension
from the resolved profile and writes:

```text
<outputdir>/<output subdirectories>/<slug>.<profile extension>
```

Two profiles can resolve to the same extension. For example, a stream-copy
profile can produce the same extension as a re-encoding profile for the same
input. SReview then writes both to the same path, and the later profile
overwrites the earlier one. Choose output profiles with distinct extensions
and check the extension each profile resolves to for your input.

You can also set the extension explicitly in an `extra_profiles` override.
The attribute is `exten`:

```perl
$output_profiles = ['webm', 'archivemp4'];
$extra_profiles = {
    archivemp4 => {
        parent   => 'mp4',
        settings => { exten => 'archive.mp4' },
    },
};
```

This keeps the parent profile's encoding settings but changes the output
filename extension, which is useful for keeping two otherwise-colliding
profiles apart.

## Custom profiles

`extra_profiles` is the SReview option that passes ad-hoc profile definitions
to Media::Convert:

```perl
$output_profiles = ['webm', 'archivemp4'];
$extra_profiles = {
    archivemp4 => {
        parent   => 'mp4',   # a Media::Convert profile name
        settings => { ... }, # settings accepted by that profile
    },
};
```

The meaning of `parent` and `settings`, the list of available parent profiles,
and the attributes that can be set are all defined by Media::Convert; see its
documentation. An `extra_profiles` entry with the same name as a built-in
profile overrides that name for every lookup, including previews.

## Multi-pass encoding

`video_multi_profiles` maps profile names to a boolean:

```perl
$video_multi_profiles = {
    av1  => 0,
    copy => 0,
    mp4  => 0,
};
```

A profile that is not listed defaults to multi-pass enabled. The SReview
default disables it for `av1` and `copy`. Two-pass encoding can improve
quality at the same bitrate, but roughly doubles encoding time. It leaves a
multipass log next to each output file, named
`<slug>.<extension>-multipass-0.log`. This only happens when the output
collection uses the `direct` access method. With other access methods the log
is written next to the encoder's local output file and is not stored in the
collection, because SReview does not create a file object for it.

## Metadata and license

The default `metadata_templates` include a `license` tag whose value is
`video_license`. If `video_license` is unset, the template renders empty and
the tag is omitted. Whether the tag is stored depends on the output
container.

Other metadata templates set title, event, speakers, track, date, recording
location, synopsis, subtitle, and URL. See the
[transcoding reference](transcoding.md) and the
[configuration reference](../configuration/all-options.md).

## Configuration

| Option | Default | Effect |
|---|---|---|
| `output_profiles` | `["webm"]` | Profile names to encode during `sreview-transcode`. |
| `input_profile` | _unset_ | Reference profile for credits and injection transcodes. When unset, the main cut is used as the reference. |
| `extra_profiles` | `{}` | Ad-hoc profile definitions and overrides passed to Media::Convert. |
| `video_multi_profiles` | `{"av1":0,"copy":0}` | Per-profile multi-pass toggle. Unlisted profiles default to enabled. |
| `video_license` | _unset_ | Value for the `license` metadata tag. |

Keep `input_profile` aligned with the main cut. If the credit videos are
encoded with settings that cannot be concatenated with the cut, the final
transcode fails. See [transcoding](transcoding.md) for the concatenation
step.

## Common failures

- **A profile cannot be resolved.** Check the spelling and case of the name
  against the Media::Convert profile list. For an `extra_profiles` entry,
  check its `parent`.
- **A stream-copy profile fails.** The input codecs may not be supported for
  a copy profile. Use a re-encoding profile or check the Media::Convert
  documentation.
- **A profile is unsupported by the installed ffmpeg.** Choose a different
  profile or install an ffmpeg build with the required encoder.
- **An output file is missing or overwritten.** Two profiles produced the
  same extension. Check the extension each profile resolves to.
- **A custom setting is rejected.** The `settings` keys must be accepted by
  the parent profile. See the Media::Convert documentation.
- **The final transcode fails while concatenating credits.** `input_profile`
  does not match the main cut encoding.
- **Multipass logs accumulate with `direct` access.** Multi-pass encoding
  writes `<slug>.<extension>-multipass-0.log` beside each output when the
  output collection uses the `direct` access method. Other access methods do
  not store the log in the collection. Check the output collection; cleanup
  is a separate upload concern.

## See also

- [Use a custom output profile](../../how-to/custom-output-profile.md)
- [`sreview-transcode`](../cli/sreview-transcode.md)
- [`sreview-inject`](../cli/sreview-inject.md)
- [`sreview-previews`](../cli/sreview-previews.md)
- [Transcoding](transcoding.md)
- [Injection](injection.md)
- [Previews](previews.md)
- [No-transcode output](notranscode.md)
- [Configuration options](../configuration/all-options.md)
- [Media processing overview](index.md)
- [Media::Convert::Asset](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset)
- [Media::Convert::Asset::ProfileFactory](https://metacpan.org/pod/Media%3A%3AConvert%3A%3AAsset%3A%3AProfileFactory)
