# Released metadata

**Audience:** integrators who build a publishing site or catalogue from
SReview's finished videos.

The web application exposes a public JSON catalogue at:

```text
GET /released
```

It describes the configured event, the output formats, and every talk in
state `done`. The endpoint does not require authentication; restrict it at
the reverse proxy if it should not be public.

## Response shape

A populated response looks like:

```json
{
  "conference": {
    "title": "testevent",
    "date": ["2026-06-01", "2026-06-02"],
    "video_formats": {
      "default": {
        "vcodec": "vp9",
        "acodec": "opus",
        "resolution": "320x240",
        "bitrate": "750k"
      },
      "mp4": {
        "vcodec": "h264",
        "acodec": "aac",
        "resolution": "320x240",
        "bitrate": "1116.207k"
      }
    }
  },
  "videos": [
    {
      "title": "A quickstart talk",
      "speakers": ["Sammy Speaker"],
      "description": "An example talk.",
      "start": "2026-06-01 13:00:00+02",
      "end": "2026-06-01 13:05:00+02",
      "room": "main",
      "eventid": "quickstart-talk",
      "details_url": "https://event.example.org/talks/quickstart-talk",
      "video": "testevent/main/2026-06-01/quickstart-talk.webm"
    }
  ]
}
```

Fields that are not configured are omitted, and the number of formats
depends on `output_profiles`.

## Conference fields

| Field | Meaning |
|---|---|
| `title` | The configured `event` name. |
| `date` | Two-element array: the earliest start date and latest end date over all talks in the event, not only `done` talks. |
| `video_formats` | One entry per output profile. The first profile is keyed `default`; later profiles use their configured profile name. |

Each `video_formats` entry contains:

| Field | Meaning |
|---|---|
| `vcodec` | Video codec name from the profile. |
| `acodec` | Audio codec name from the profile. |
| `resolution` | Video size, such as `320x240`. |
| `bitrate` | Video bitrate with a `k` suffix when numeric, or an empty string. |

The format metadata is probed from the first raw file found for the event.
If the event has no raw file, the endpoint returns an empty JSON object.

## Video fields

| Field | Meaning |
|---|---|
| `title` | Talk title, followed by a space and the subtitle when a subtitle is set. |
| `speakers` | Array of speaker names, ordered by name. |
| `description` | Talk description. |
| `start`, `end` | Talk start and end timestamps as stored in the database. |
| `room` | Room name. |
| `eventid` | The talk's upstream ID, not the SReview database ID. |
| `details_url` | Event-site URL for the talk, present only when `eventurl_format` is set. |
| `video` | Relative path of the primary output file. |

The `video` path is built from `output_subdirs`, the talk slug, and the
extension of the first output profile:

```text
<output subdirectories>/<slug>.<default profile extension>
```

It is relative: it does not include `outputdir`, a scheme, a host, or a
leading slash. The publishing site must add its own public base path.

`details_url` is rendered from `eventurl_format` with `slug`, `room`, `date`,
`event`, `event_output`, `upstreamid`, and `year`. It is not rendered with the
talk object.

## Empty responses

The endpoint returns an empty JSON object (`{}`) in these cases:

- the configured event has no raw files;
- the event has no talks in state `done`.

A non-empty response always has both `conference` and `videos`.

## Publishing integration

The endpoint lists only the primary output file for each talk. Additional
output profiles are described in `conference.video_formats` but do not get a
per-video URL field. Derive those paths from the same `output_subdirs` and
slug if they are published too.

`output_video_url_format` is not used by this endpoint. It drives
`$talk->output_video_urls` for the final-review page. The released catalogue
uses `eventurl_format` for `details_url` and builds `video` from the output
layout.

## Ecosystem

The catalogue is designed to feed the other DebConf video team publishing
tools:

| Project | Role |
|---|---|
| [`archive-meta`](https://salsa.debian.org/debconf-video-team/archive-meta) | Direct consumer. Its `tools/sreview.py` downloads `/released` and converts it into the team's YAML archive metadata. |
| [`peertube`](https://salsa.debian.org/debconf-video-team/peertube) | Uploads archive-meta videos to PeerTube. |
| [`youtube`](https://salsa.debian.org/debconf-video-team/youtube) | Uploads archive-meta videos to YouTube. |
| [`videoplayer`](https://salsa.debian.org/debconf-video-team/videoplayer) | Browser player built on archive-meta. |
| [`debconf-kodi`](https://salsa.debian.org/debconf-video-team/debconf-kodi) | Kodi add-on built on archive-meta. |

`archive-meta` is the bridge between SReview and the upload targets; the
PeerTube and YouTube tools work from the archive metadata rather than calling
`/released` themselves.

## Configuration

| Option | Effect |
|---|---|
| `event` | Event name reported in `conference.title` and used to select talks. |
| `output_profiles` | Determines `video_formats` and the extension of the primary `video`. |
| `extra_profiles` | Custom profile definitions used to resolve format metadata. |
| `output_subdirs` | Path components in the `video` field. |
| `eventurl_format` | Generates `details_url` when set. |
| `inputglob`, `accessmethods` | Locate the raw file used to probe format metadata. |

## Common failures

- **The endpoint returns `{}`.** There is no raw file for the event, or no
  talk has reached state `done`.
- **`details_url` is missing.** Set `eventurl_format`.
- **The `video` path does not match the published file.** Check
  `output_subdirs`, the talk slug, and the first output profile's extension.
  Changing profiles or subdirectories after transcoding leaves the catalogue
  pointing at the old layout.
- **The video URL does not work.** The `video` field is relative; prepend the
  public output base URL on the publishing site.
- **A talk is missing.** The endpoint only lists talks in state `done`.
- **A non-default format has no per-video URL.** That is expected; only the
  primary format has a `video` field.

## See also

- [State machine](../state-machine.md)
- [Media processing](../media-processing/index.md)
- [Encoding profiles](../media-processing/profiles.md)
- [Files and collections](../files/index.md)
- [Configuration options](../configuration/all-options.md)
- [Tutorial chapter 9: Administration](../../tutorial/09-administration.md)
