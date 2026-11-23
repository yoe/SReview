# Database schema

**Audience:** administrators and developers who need the actual database
layout.

The schema is created and upgraded by the Mojo::Pg migrations in
`SReview::Db`. This page describes the current public schema; the migrations
remain the source of truth.

## Entity relationships

```mermaid
erDiagram
    EVENTS {
        int id PK
        string name
        int time_offset
    }
    ROOMS {
        int id PK
        string name
        string altname
        string outputname
    }
    TRACKS {
        int id PK
        string name
        string email
    }
    SPEAKERS {
        int id PK
        string name
        string email
        int event FK
    }
    USERS {
        int id PK
        string email
        boolean isadmin
        boolean isvolunteer
    }
    TALKS {
        int id PK
        int event FK
        int room FK
        int track FK
        int reviewer FK
        string slug
        string nonce
        timestamptz starttime
        timestamptz endtime
        talkstate state
        jobstate progress
    }
    RAW_FILES {
        int id PK
        int room FK
        string filename
        timestamptz starttime
        timestamptz endtime
        string stream
    }
    PROPERTIES {
        int id PK
        string name
    }
    CORRECTIONS {
        int talk FK
        int property FK
        string property_value
    }
    COMMENTLOG {
        int id PK
        int talk FK
        string comment
        string state
    }
    SPEAKERS_TALKS {
        int speaker FK
        int talk FK
    }
    SPEAKERS_EVENTS {
        int speaker FK
        int event FK
        string upstreamid
    }

    EVENTS ||--o{ TALKS : contains
    EVENTS ||--o{ SPEAKERS : lists
    ROOMS ||--o{ TALKS : hosts
    ROOMS ||--o{ RAW_FILES : records
    TRACKS |o--o{ TALKS : groups
    USERS |o--o{ TALKS : reviews
    TALKS ||--o{ SPEAKERS_TALKS : has
    SPEAKERS ||--o{ SPEAKERS_TALKS : appears
    SPEAKERS ||--o{ SPEAKERS_EVENTS : appears
    EVENTS ||--o{ SPEAKERS_EVENTS : groups
    TALKS ||--o{ CORRECTIONS : has
    PROPERTIES ||--o{ CORRECTIONS : defines
    TALKS ||--o{ COMMENTLOG : logs
    TALKS }o..o{ RAW_FILES : overlaps
```

The dashed `TALKS`–`RAW_FILES` relationship is logical, not a foreign key:
`raw_talks` derives it from room, time overlap, and active stream.

## Enumerations

### `talkstate`

```text
waiting_for_files, cutting, generating_previews, notification, preview,
transcoding, fixuping, uploading, publishing, notify_final, finalreview,
announcing, transcribing, syncing, done, injecting, remove, removing,
broken, needs_work, lost, ignored, uninteresting
```

The order matters: comparisons such as “before preview” use the enum order.
The complete state semantics are in the [state machine](../state-machine.md).

### `jobstate`

```text
waiting, scheduled, running, done, failed
```

See the state machine for progress semantics.

## Schedule and talk tables

### `events`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `name` | varchar, not null | Event name used by `event`. |
| `time_offset` | integer, not null, default 0 | Event time offset. |
| `inputdir` | varchar | Optional event input directory. |
| `outputdir` | varchar | Optional event output directory. |

### `rooms`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `name` | varchar | Display name. |
| `altname` | varchar | Alternate name used by detection. |
| `outputname` | varchar | Name used in output paths when set. |

### `tracks`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `name` | varchar | Track name. |
| `email` | varchar | Track manager address for notifications. |
| `upstreamid` | varchar | Stable schedule ID. |

### `speakers`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `email` | varchar | Speaker email. |
| `name` | varchar, not null | Speaker name. |
| `upstreamid` | varchar | Stable schedule ID. |
| `event` | integer | Foreign key to `events`. |

### `speakers_talks`

| Column | Type | Notes |
|---|---|---|
| `speaker` | integer | Foreign key to `speakers`. |
| `talk` | integer | Foreign key to `talks`. |

Primary key on `(speaker, talk)`.

### `speakers_events`

| Column | Type | Notes |
|---|---|---|
| `speaker` | integer | Foreign key to `speakers`. |
| `event` | integer | Foreign key to `events`. |
| `upstreamid` | varchar | Schedule ID in that event. |

### `talks`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `room` | integer, not null | Foreign key to `rooms`. |
| `slug` | varchar, not null | Output filename stem; unique per event. |
| `nonce` | varchar, not null | Random review/injection token; unique. |
| `starttime`, `endtime` | timestamptz, not null | Constraint requires `starttime < endtime`. |
| `title` | varchar, not null | Talk title. |
| `event` | integer, not null | Foreign key to `events`. |
| `state` | `talkstate`, not null, default `waiting_for_files` | Workflow state. |
| `progress` | `jobstate`, not null, default `waiting` | Current job progress. |
| `comments` | text | Legacy alternate comment field; not used by the current workflow. |
| `upstreamid` | varchar | Stable schedule ID. |
| `subtitle` | varchar | Subtitle. |
| `prelen`, `postlen` | interval | Lengths of the cut's pre/post fragments. |
| `track` | integer | Foreign key to `tracks`. |
| `reviewer` | integer | Foreign key to `users`. |
| `perc` | integer | Transcode percentage. |
| `apologynote` | text | Apology note shown in the apology slide. |
| `description` | text | Long description. |
| `active_stream` | varchar, not null, default empty | Stream selected for the talk. |
| `flags` | jsonb | Boolean talk flags such as `can_inject`. |
| `extra_data` | jsonb | Imported extra schedule data. |
| `current_step`, `total_steps` | integer | Transcode progress counters. |

`talks` has a unique constraint on `(event, slug)` and on `nonce`.

## Raw files

### `raw_files`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `filename` | varchar, not null | Collection-relative name; unique. |
| `room` | integer, not null | Foreign key to `rooms`. |
| `starttime`, `endtime` | timestamptz | Detected start and end. |
| `stream` | varchar, not null, default empty | Stream name; empty for the primary stream. |
| `mtime` | integer | Modification time used for re-probing. |
| `collection_name` | varchar | Collection holding the file. |

## Review data

### `properties`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `name` | varchar | Property name, such as `serial`, `offset_start`, or `length_adj`. |
| `description` | varchar | Description. |
| `helptext` | varchar | Help text. |

### `corrections`

| Column | Type | Notes |
|---|---|---|
| `talk` | integer, not null | Foreign key to `talks`. |
| `property` | integer, not null | Foreign key to `properties`. |
| `property_value` | varchar | Correction value. |

Primary key on `(talk, property)`. A trigger function handles correction
writes.

### `commentlog`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `talk` | integer | Foreign key to `talks`. |
| `comment` | text | Comment text. |
| `state` | varchar | Talk state when the comment was logged. |
| `logdate` | timestamptz, not null, default now | Log timestamp. |

## Users

### `users`

| Column | Type | Notes |
|---|---|---|
| `id` | serial | Primary key. |
| `email` | varchar | Unique login address. |
| `password` | text | `crypt()` password hash. |
| `isadmin` | boolean, default false | Administrator flag. |
| `room` | integer | Optional room restriction; foreign key to `rooms`. |
| `name` | varchar | Display name. |
| `isvolunteer` | boolean, default false | Volunteer flag. |
| `last_seen` | timestamptz | Last page request of the user while logged in. |

## Internal tables

### `mojo_migrations`

| Column | Type | Notes |
|---|---|---|
| `name` | text, primary key | Migration set: `init` or `code`. |
| `version` | bigint, not null | Applied version. |

### `config_overrides`

Present in the schema but not used by the current main workflow.

## Views

| View | Purpose |
|---|---|
| `talk_list` | Read model used by the web interface and scripts. Joins talks to events, rooms, and tracks, adds `speakerlist(talks.id)`, output fields, and state/progress. |
| `raw_talks` | Pairs talks with overlapping raw files in the same room and active stream, computing overlap, total coverage, and starting offsets. |
| `mailers` | Speaker email addresses with talk nonce and title, used by notifications. |
| `last_room_files` | Auxiliary view of the latest raw file per room; not part of the main workflow. |

`talk_list` is a convenience read model, not a source of truth. The normalized
tables remain authoritative.

## Functions

| Function | Purpose |
|---|---|
| `speakerlist(integer)` | Returns the formatted speaker list for a talk. |
| `speakeremail(integer)` | Returns speaker email data for a talk. |
| `state_next(talkstate)` | Computes the next talk state. |
| `adjusted_raw_talks(...)` | Applies correction offsets and audio margins to raw-file coverage. |
| `corrections_redirect()` | Trigger function used when corrections are written. |

The `pgcrypto` extension supplies `gen_random_bytes`, `crypt`, and related
functions; `plpgsql` supplies the procedural language.

## Related database pages

- [Database access and common queries](index.md)
- [Upgrades and migrations](../operations/upgrades.md)
- [Add a database migration](../../developer/database-migrations.md)
- [Architecture and data model](../concepts/architecture.md)
- [State machine](../state-machine.md)
