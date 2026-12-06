# Architecture and data model

**Audience:** administrators and integrators who need to understand how the
parts fit together. For a guided introduction, start with the
[Tutorial](../../tutorial/index.md).

SReview is a database-centred pipeline. One process records the schedule,
another records the raw files, the web interface lets people review and
correct talks, and a dispatcher runs media jobs when a talk reaches the
appropriate state. The processes do not call each other directly; they
coordinate through PostgreSQL and the file collections.

## 1. Runtime components

| Component | Responsibility |
|---|---|
| PostgreSQL | The coordination point. Stores the schedule, talks, raw-file metadata, state and progress, corrections, comments, users, and configuration overrides. |
| `sreview-web` | The Mojolicious web application. Serves the overview, review pages, administration pages, API, and released metadata. It reads and writes the database and serves the intermediate collection; it does not run media jobs. |
| `sreview-dispatch` | Polls the database, advances talks whose current step is done, and runs the command configured in `state_actions`. It can run the command directly, or submit it to a Distributed Resource Manager. |
| `sreview-import` | Synchronizes the event schedule into the database. It creates or updates events, rooms, tracks, speakers, and talks. |
| `sreview-detect` | Scans the input collection, records raw-file metadata, and sets a talk's progress according to the overlapping recording time. |
| Per-state scripts | `sreview-cut`, `sreview-previews`, `sreview-transcode`, `sreview-upload`, `sreview-notify`, and the other commands that do the actual work for a state. Each receives a talk ID and reads the rest from the database and configuration. |
| File collections | The input, intermediate, and output storage. Access is abstracted by `SReview::Files`; the backend can be direct filesystem access, S3, SFTP, or HTTP. |

The web application applies database migrations when it starts. The
dispatcher does not own the schema; it expects the database to have been
initialized.

The compact form is:

```text
schedule file -> sreview-import -> PostgreSQL
camera files  -> sreview-detect -> PostgreSQL
PostgreSQL    -> sreview-dispatch -> state script -> file collection
web browser   -> sreview-web     -> PostgreSQL
```

The detailed flow is:

```mermaid
flowchart TB
    SCHEDULE[(Schedule file)] --> IMPORT[sreview-import]
    IMPORT --> DB[(PostgreSQL)]
    INPUT[(Input collection)] --> DETECT[sreview-detect]
    DETECT --> DB
    DB <--> WEB[sreview-web]
    DB --> DISPATCH[sreview-dispatch]
    DISPATCH --> CUT[sreview-cut]
    DISPATCH --> PREVIEW[sreview-previews]
    DISPATCH --> TRANS[sreview-transcode]
    DISPATCH --> UPLOAD[sreview-upload]
    CUT --> INTER[(Intermediate collection)]
    PREVIEW --> INTER
    INTER --> WEB
    TRANS --> OUTPUT[(Output collection)]
    UPLOAD --> OUTPUT
```

In normal operation, the dispatcher is the component that starts state
scripts. A script does not call the next script; it updates the talk's
progress, and the dispatcher advances the state on a later pass. That
indirection is what makes it possible to replace the dispatcher with a
scheduler or to run different states on different hosts.

## 2. The processing flow

| Stage | Driver | Main input | Main output |
|---|---|---|---|
| Schedule import | `sreview-import` | Schedule file or URL | Event, room, track, speaker, and talk rows |
| Detection | `sreview-detect` | Files in the input collection | `raw_files` rows and talk progress |
| Cutting | `sreview-cut` | Raw files for the talk and its room | Main, pre, and post fragments in the intermediate collection |
| Preview generation | `sreview-previews` | Intermediate main and context fragments | Browser-playable review videos and audio-channel files |
| Review | Reviewer and `sreview-web` | Preview, comments, corrections | Correction rows and a new review serial |
| Transcoding | `sreview-transcode` | Approved cut, credit templates, metadata | Final profile files in the output collection |
| Publishing | `sreview-upload` or a direct output URL | Output collection | Files at the published URL |
| Notification | `sreview-notify` | Talk, preview or final URL | Email or command actions |

The full state list and the allowed transitions are in the
[state machine reference](../state-machine.md). This page explains the
architectural flow, not every transition.

The key distinction is:

- **State** is the pipeline position: `waiting_for_files`, `cutting`,
  `preview`, `transcoding`, `done`, and so on.
- **Progress** is the status of the current step: `waiting`, `scheduled`,
  `running`, `done`, or `failed`.

`state_actions` maps a state to the command that performs its work. The
dispatcher selects talks whose progress is `waiting` and whose state has an
entry in `state_actions`. A state without an entry is ignored by that
dispatcher; the talk remains waiting until another dispatcher or an
administrator handles it. See
[Running the system](../../tutorial/10-running-the-system.md) for the
operational view.

## 3. The database model

The data model separates the schedule, the recordings, the review decisions,
and user accounts.

```mermaid
erDiagram
    EVENTS ||--o{ TALKS : contains
    ROOMS ||--o{ TALKS : hosts
    ROOMS ||--o{ RAW_FILES : records
    TRACKS ||--o{ TALKS : groups
    USERS ||--o{ TALKS : reviews
    TALKS ||--o{ SPEAKERS_TALKS : has
    SPEAKERS ||--o{ SPEAKERS_TALKS : appears
    TALKS ||--o{ CORRECTIONS : has
    PROPERTIES ||--o{ CORRECTIONS : defines
    TALKS ||--o{ COMMENTLOG : logs
```

| Table | Purpose |
|---|---|
| `events` | The event name, time offset, and optional event input/output directory names. Talks belong to an event. |
| `rooms` | Recording rooms. `name` is the schedule/display name, `altname` is the alternate name used by detection, and `outputname` is used in output paths when configured. |
| `tracks` | Conference tracks, including an optional track email used for notifications. A talk may have no track. |
| `speakers` | Speaker name, email, upstream ID, and event. The `speakers_talks` join table associates speakers with talks. |
| `talks` | The central row: event, room, track, title, subtitle, description, start and end time, slug, nonce, state, progress, reviewer, flags, active stream, apology note, pre/post lengths, and progress counters. |
| `raw_files` | One row per input recording: collection-relative filename, room, start and end time, stream, modification time, and collection name. Filenames are unique. |
| `corrections` | The current correction value for each talk/property pair. The `properties` table defines the available properties, including the review `serial`. |
| `commentlog` | The comment history for a talk, including the state at the time of the comment. |
| `users` | Login accounts, password hashes, administrator and volunteer flags, and an optional room restriction. |
| `config_overrides` | Present in the schema but not used by the current main workflow. |

Three views are part of the normal workflow:

| View | Purpose |
|---|---|
| `talk_list` | The read model used by the web application and several scripts. It joins talks to events, rooms, and tracks and adds the speaker list. |
| `raw_talks` | Pairs talks with overlapping raw files in the same room and active stream. It computes the intersection, total overlap, and the starting offset within the raw file. |
| `mailers` | The notification recipient list: speaker emails plus track emails for each talk. |

`raw_talks` is the basis for detection and correction logic: a talk is fully
covered when the summed overlap is at least its scheduled length, less the
five-second tolerance. The `adjusted_raw_talks` function applies the
correction offsets and the audio margin used by cutting. The
`last_room_files` view is auxiliary and is not used by the main processing
path.

`talk_list` is a convenience read model, not a source of truth. The source
of truth is the normalized set of `talks`, `events`, `rooms`, `tracks`,
`speakers`, and `raw_files` rows.

## 4. File collections

SReview uses three required collections:

| Collection | Configuration | Contents |
|---|---|---|
| Input | `inputglob` | Raw recordings, as they arrive from the camera or recording system. |
| Intermediate | `pubdir` | Cut fragments, preview videos, credit images, and audio-channel files used by the review page. |
| Output | `outputdir` | Final transcoded files produced for publication. |

Additional collections can exist for injection and copying. The
`accessmethods` configuration selects the implementation for each collection;
the implementation can differ per collection and per host. The
[configuration reference](../configuration/all-options.md) lists the exact
options, and the deployment chapters cover storage layouts.

The output collection is either published by an upload action or served
directly from its final URL.

### Serving the intermediate collection

The intermediate collection must be available over HTTP(S) to the reviewer's
browser. The review page embeds preview videos and audio-channel files by URL;
it does not read them from the server's filesystem. When the intermediate
collection is not served, the review page loads but its videos and audio
players do not play.

Two configuration values control this:

- `pubdir` is the filesystem location of the intermediate collection.
- `vid_prefix` is the URL prefix that the review and confirmation pages put
  in front of each intermediate file's relative path. The templates build
  URLs such as:

  ```text
  <vid_prefix>/<relative_name>/main.<preview_exten>
  <vid_prefix>/<relative_name>/post.<preview_exten>
  <vid_prefix>/<relative_name>/audio0.ogg
  ```

`vid_prefix` is only a URL prefix. It does not make `sreview-web` serve the
files and it does not proxy another host. The files must be served separately
at the resulting URLs.

The supported arrangements are:

| Arrangement | `vid_prefix` | What must serve the files |
|---|---|---|
| Same web service, same root | empty string | `sreview-web` itself. It adds `pubdir` to its static paths and serves the files at `/<relative_name>/...`. |
| Same web service, under `/video` | `/video` | A reverse-proxy alias or web-server mapping from `/video/` to `pubdir/`. The default is `/video`, so this mapping is required unless you change it. |
| Separate media host | `https://media.example.org/review` | A web server, object-store endpoint, or CDN that exposes the same relative paths under that prefix. |
| Object storage for intermediate files | the object store's public base URL | The bucket or CDN endpoint. `sreview-web` does not fetch and proxy objects for the review page. |

Do not add a trailing slash to `vid_prefix`; the templates add the separator.
If the value contains a host, the web application adds that host to the
`media-src` part of its Content-Security-Policy. `finalhosts` adds extra hosts
for final-review videos. The final-review page uses
`output_video_url_format`, not `vid_prefix`.

For example:

```perl
# The web service serves pubdir at the site root.
$vid_prefix = '';

# A reverse proxy maps /video/ to pubdir/.
$vid_prefix = '/video';

# A separate media server exposes the same relative paths.
$vid_prefix = 'https://media.example.org/review';
```

The intermediate collection is not the output collection. Serving or
publishing the intermediate files does not publish the final videos; see the
`outputdir` entry in the
[configuration reference](../configuration/all-options.md) and the
[`sreview-upload` reference](../cli/sreview-upload.md).

## 5. Terminology

| Term | Meaning |
|---|---|
| **Event** | A conference or other schedule grouping. A talk belongs to one event. |
| **Room** | A physical recording location. Raw filenames and talks are matched by room. |
| **Track** | A thematic grouping within an event. A talk may have no track. |
| **Speaker** | A person associated with a talk. Speakers and talks have a many-to-many relationship. |
| **Talk** | A scheduled item with a title, time, room, event, and review state. |
| **Raw file** | An unprocessed recording in the input collection. Its database record is in `raw_files`. |
| **Collection** | A named media store, such as input, intermediate, or output. |
| **Correction** | A reviewed adjustment to start, end, length, audio offset, or audio channel. Corrections are stored per talk/property. |
| **Review serial** | A counter incremented for each review round; it identifies the generated preview and is stored with corrections. |
| **Nonce** | A stable random identifier used in review, final-review, and injection URLs. It is not a one-time token. |
| **Slug** | The stable filename component for a talk in the output collection. Changing it after publication breaks existing output paths. |
| **State** | The pipeline position of a talk. |
| **Progress** | The status of the current state's work. |

For the meaning and transitions of every state, see the
[state machine reference](../state-machine.md). For the operational
consequences of state and progress, see
[Running the system](../../tutorial/10-running-the-system.md).
