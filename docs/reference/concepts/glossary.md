# Glossary

**Audience:** anyone looking up an SReview term.

This glossary covers SReview's own terms. External modules, services, and
formats are named where relevant but are not defined here; see their own
documentation. For the processing model and database relationships, see
[Architecture and data model](architecture.md). For the complete state list,
see the [state machine reference](../state-machine.md).

## Core data model

| Term | Meaning |
|---|---|
| **Event** | A conference or other schedule grouping. A talk belongs to one event. The dispatcher processes the event named by the `event` configuration. The web interface uses that event by default, but the overview page has an event selector that can show another event. |
| **Schedule** | The upstream source of talk times and metadata, such as YAML, Pentabarf XML, Wafer, or ICS. `sreview-import` reads it through the parser named by `schedule_format`. |
| **Room** | A physical recording location. `name` is the schedule and display name; `altname` is the alternate name used by detection; `outputname` is used in output paths when configured. |
| **Track** | A thematic grouping within an event. A talk may have no track. A track may have an email address used for notifications. |
| **Speaker** | A person associated with a talk. Speakers and talks have a many-to-many relationship. |
| **Talk** | A scheduled item with a title, time, room, event, and review state. The `talks` table is the central row. |
| **Talk flag** | A boolean property stored in `talks.flags`, such as `can_inject`. Flags can be set by the schedule and are used by injection and dispatcher flag filters. |
| **Raw file** | An unprocessed recording in the input collection. Its database record is in `raw_files` and includes the room, start and end time, stream, modification time, and collection name. |
| **Recording** | The media recorded for a talk. In the database, recordings are represented by one or more raw files. |
| **Collection** | A named media store: input, intermediate, output, or an extra collection. |
| **Access method** | The implementation used to read and write a collection: direct filesystem access, S3, SFTP, HTTP, or HTTP::nginx::JSON. The `accessmethods` configuration selects it per collection. |
| **Relative name** | The path of a file inside a collection, independent of the access method or the host-specific base path. |
| **Input collection** | The collection holding raw recordings, configured by `inputglob`. |
| **Intermediate collection** | The collection holding cut fragments, previews, credit images, and audio-channel files. It is configured by `pubdir` and must be served to the review page. |
| **Output collection** | The collection holding final transcoded files, configured by `outputdir`. It is published by `sreview-upload` or served directly from its final URL. |
| **Extra collection** | An additional named collection used by `sreview-copy` or injection. It is configured by `extra_collections`. |
| **Correction** | A reviewer adjustment to the start, end, length, audio offset, or audio channel. Corrections are stored per talk/property in the `corrections` table. |
| **Correction property** | A named review correction in the `properties` table, such as `length_adj`, `offset_start`, `offset_end`, `offset_audio`, or `audio_channel`. |
| **Review comment** | Free-text review notes for a talk, stored in `commentlog` together with the state at the time of the comment. |
| **Review round** | One cycle of review, correction, and re-cut. The review serial counts the rounds. |
| **Review link** | The `/r/<nonce>` URL that opens a talk's preview review page. |
| **Anonymous review** | A review mode enabled by `anonreviews` that allows reviewing through a talk's review link without an account. |
| **Review serial** | A counter incremented for each review round. It is stored with corrections and identifies the generated preview. |
| **Nonce** | A stable random identifier used in review, final-review, and injection URLs. It is not a one-time token. |
| **Slug** | The stable filename component for a talk in the output collection. Changing it after publication breaks existing output paths. |
| **Upstream ID** | A stable identifier from the schedule used to match talks, tracks, and speakers on re-import. |
| **Active stream** | The raw-file stream selected for a talk. The default empty value selects the recording whose `stream` is empty; which recording that is depends on the recording setup. |
| **State** | The pipeline position of a talk, such as `waiting_for_files`, `preview`, or `done`. |
| **Progress** | The status of the current state's work: `waiting`, `scheduled`, `running`, `done`, or `failed`. |

## Processing and media

| Term | Meaning |
|---|---|
| **Detection** | The process of scanning the input collection, probing raw files, and recording their time ranges so talks can be matched to media. |
| **Probe** | Reading a media file's duration and metadata during detection or re-probing. |
| **Overlap** | The time interval shared by a raw file and a talk. The `raw_talks` view sums overlapping intervals to determine coverage. |
| **Gap** | A part of a talk's scheduled interval not covered by any raw file. Gaps are excluded from the cut. |
| **Dispatcher** | `sreview-dispatch`. It polls the database and runs the state action for talks whose progress is waiting. It can run the command directly or submit it to a Distributed Resource Manager. |
| **Job** | The work performed for a state by a state script. Its progress is tracked separately from the talk state. |
| **State action** | The command mapped to a state by `state_actions` and run by the dispatcher. |
| **Cut** | The process of extracting the talk interval from raw files, producing main, pre, and post fragments. |
| **Fragment** | A main, pre, or post video produced by cutting. |
| **Fixup** | A command applied at cut time from `cut_fixups`. The main video filename is appended as its final argument. |
| **Preview** | A browser-playable review video generated by `sreview-previews` from the cut fragments. |
| **Transcode** | Re-encoding the approved cut into the final output profile or profiles, with credits and metadata. |
| **Transcoding profile** | A named output format in `output_profiles`, `input_profile`, or `extra_profiles`. |
| **Multi-pass encoding** | Two-pass encoding controlled by `video_multi_profiles`. It leaves a multipass log beside the output file when the collection uses the `direct` access method. |
| **Audio channel** | The audio channel selected during review: 0 for the main channel, 1 for the backup channel, or 2 for both mixed together. |
| **Audio normalization** | Loudness normalization of the cut audio, controlled by `normalizer` (`ffmpeg`, `bs1770gain`, or `none`). |
| **Credits** | Opening and closing templates (`preroll_template`, `postroll_template`) and the apology slide used when a recording had technical issues. |
| **Apology slide** | An image inserted after the opening credits when a talk has an apology note and `apology_template` is configured. |
| **Template** | An SVG, Synfig, or Mojo template used for credits, metadata, or email. `template_format` selects SVG or Synfig. |
| **Injection** | Supplying or replacing a recording through `/i/<nonce>` and processing it with `sreview-inject`. |
| **Transcription** | Optional transcript or subtitle generation by `sreview-transcribe` using `transcribe_command`. |
| **Output subdirectory** | A path component under the output collection selected by `output_subdirs`, such as event, room, or date. |
| **Cleanup** | Removal of intermediate or output files after publishing, controlled by `cleanup`. |
| **Publish** | Making output files available at their final URL, either through `sreview-upload` or by serving the output collection directly. |
| **Publishing action** | An upload, removal, or sync action run by `sreview-upload`, configured by `upload_actions`, `remove_actions`, or `sync_actions`. |
| **Unpublish** | Removing a published output after final review. The talk moves through `remove` and `removing` back to `waiting_for_files`. |

## Review and operations

| Term | Meaning |
|---|---|
| **Review** | The human check of a talk's preview: correcting start/end or audio, commenting, approving, or marking the talk broken, needing work, lost, or ignored. |
| **Final review** | The human check of the final output before announcement. It is the `finalreview` state. |
| **Administrator** | A user with the `isadmin` flag. Administrators can access the admin area and perform administrative actions. |
| **Volunteer reviewer** | A user who reviews assigned talks. The user account is marked with the `isvolunteer` flag. |
| **Volunteer queue** | The volunteer review list that claims unassigned preview talks for a volunteer. |
| **Overview page** | The web page listing talks for an event, with filters and admin edit controls. |
| **Admin area** | The web administration pages for events, rooms, tracks, users, and broken talks. |
| **Broken-talks view** | The admin page listing talks in problem states such as `broken`, `needs_work`, `lost`, `ignored`, or `uninteresting`. |
| **Notification** | Email or command actions when a preview is ready, configured by `notify_actions` and `notify_commands`. |
| **Announcement** | Email or command actions when the finished video is available, configured by `announce_actions` and `announce_commands`. |
| **Released metadata** | The JSON document at `/released` describing the event and finished videos. `eventurl_format` controls the event URL in that document. |
| **API key** | The credential for authenticated REST API requests, sent in the `X-SReview-Key` header. A logged-in web session also carries one; the global key is configured by `api_key`. |
| **REST API** | SReview's HTTP API under `/api/v1`, used to manage events, talks, raw files, corrections, speakers, rooms, tracks, and users. |
| **DRM** | Distributed Resource Manager: the scheduler that can run dispatcher jobs. It is not Digital Rights Management. |
| **`vid_prefix`** | The URL prefix placed in front of intermediate file paths on the review page. It does not make `sreview-web` serve or proxy the files. |

## Configuration

| Term | Meaning |
|---|---|
| **Configuration file** | The Perl file SReview loads for configuration. It contains assignment statements, with defaults commented out; `sreview-config --action=update` writes it. |
| **Environment override** | A `SREVIEW_<NAME>` environment variable containing a JSON value. It overrides the configuration file. |
| **Computed option** | A configuration option whose value is derived from environment variables, such as `dbistring` or `s3_access_config`. The options list marks these `(computed)`. |
| **`SREVIEW_WDIR`** | The environment variable that selects the directory containing `config.pm`. When set, it suppresses the fallback to `./config.pm` and `/etc/sreview/config.pm`. |

## Notes

In Pentabarf XML, the word “event” has a different meaning from SReview’s:
a Pentabarf `conference` is an SReview event, while a Pentabarf `event`
element is an SReview talk. See the
[Pentabarf XML reference](../schedule/penta.md).

## See also

- [Architecture and data model](architecture.md)
- [State machine](../state-machine.md)
- [Files and collections](../files/index.md)
- [Detection and filename conventions](../detection/index.md)
- [Configuration sources and precedence](../configuration/index.md)
- [Configuration options](../configuration/all-options.md)
- [Command-line tools](../cli/index.md)
