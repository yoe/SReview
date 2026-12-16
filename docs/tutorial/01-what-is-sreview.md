# 1. What is SReview?

**Goal:** understand what SReview does, learn the words the rest of the
documentation uses, and identify the inputs and outputs of the pipeline.

This chapter has no commands. It gives you the map for the hands-on
chapters that follow.

## The problem SReview solves

A conference records talks in rooms, usually continuously. Video
recording is often secondary to the main purpose of the event: talks and
workshops for a live audience. The recording setup can therefore have
technical problems, and the resulting audio or video tracks may be poor.

SReview allows a recording to have multiple audio channels: a main channel
with lapel microphones, expected to be used for most recordings, and a
backup channel from a camera microphone that is expected to be lower
quality but is better than nothing. A recording may also have multiple
video streams of varying quality levels. SReview keeps those alternatives
available so that a usable track can be selected instead of discarding the
recording.

The schedule says when each talk was supposed to happen, but the
recordings do not stop and start at the talk boundaries. A talk may start
late, or the recording may include the previous session.

Someone has to connect the recording to the scheduled talk, cut it to the
right boundaries, and check that it is usable before it is published. For
a small event that is a few manual edits. For a multi-room event it is a
review queue with state and corrections.

Reviewing a large amount of video and audio material is a lot of work.
SReview therefore assumes that review is crowdsourced to the event's
speakers and/or organisers. Those reviewers are expected to know as little
as possible about the technical side of the pipeline; the review interface
focuses on the decision they need to make, not on the pipeline internals.

SReview coordinates that work:

1. Import the schedule so talks have times, rooms, speakers, and titles.
2. Find the raw recordings and work out which talks they cover.
3. Cut the talk and its surrounding context out of the raw files.
4. Make HTML5-compatible previews.
5. Ask a human to review the cut and record any corrections.
6. Re-cut if corrections were submitted.
7. Transcode the approved cut into the output format.
8. Publish the output files and metadata.

The [Docker quickstart](../quickstart/docker.md) runs this pipeline once
with a synthetic one-minute talk. This tutorial explains each step and
then extends it to a small conference.

## The vocabulary

| Term | Meaning in SReview |
|---|---|
| **Event** | One conference or event. Its name is set in the configuration; talks and rooms belong to it. |
| **Room** | A physical room whose recordings share a filename component and a talk schedule. |
| **Track** | An optional grouping inside an event, such as a main track or a workshop track. |
| **Speaker** | A person attached to a talk. Speakers can receive review notifications. |
| **Schedule** | The upstream source of talk times and metadata. It is imported into the database. |
| **Talk** | A scheduled item: title, description, room, start, end, and speakers. |
| **Raw file (recording)** | An unprocessed media file in the input collection. One raw file can cover several talks. The `raw_files` table stores its database record. |
| **Collection** | A storage location. SReview uses an input collection, an intermediate collection, and an output collection. |
| **Cut** | The extraction of a talk from the raw recording into a main fragment, plus pre- and post-context fragments. |
| **Preview** | An HTML5-compatible version of the cut that a reviewer can play in a browser. |
| **Review** | The human decision to approve a preview, submit corrections, or mark it broken. |
| **Correction** | A reviewer's change to a boundary, audio offset, audio channel, or other property. |
| **Transcode** | Re-encoding the approved cut into the final output profile, with credits and metadata. |
| **State** | Where a talk is in the pipeline, such as `preview` or `transcoding`. |
| **Progress** | The state of the current job: `waiting`, `scheduled`, `running`, `done`, or `failed`. |
| **Nonce** | The random identifier in a review URL. It lets a reviewer open one talk without an account. |
| **Slug** | The stable filename stem used for a talk's output. |

Despite the name, a **nonce** here is not a cryptographic nonce. It is a
stable random identifier in a talk's review URL, not a value that is used
exactly once.

Rooms and tracks are independent: a talk has a room and may have a track,
but there is no necessary mapping between them. SReview can assign
reviewers by track, by room, by speaker, or by a combination, depending on
the event.

A **talk** is the scheduled thing. A **raw file** (or recording) is the
unprocessed media file in the input collection; one raw file can cover
several talks. The `raw_files` table stores its filename, room, time range,
and stream. `sreview-detect` creates the table records; `sreview-cut` reads
them and produces the cut.

A **collection** is where files live, not a file itself. The input
collection is where raw files arrive. The intermediate collection holds
the cut fragments and previews. The output collection holds the published
files. The quickstart lab maps these to `quickstart-lab/incoming/`,
`quickstart-lab/public/`, and `quickstart-lab/output/`.

## The pipeline

```mermaid
flowchart LR
    schedule[Schedule] --> import[sreview-import]
    import --> db[(PostgreSQL)]

    recordings[Raw files] --> detect[sreview-detect]
    detect --> db

    db --> dispatch[sreview-dispatch]
    dispatch --> cut[sreview-cut]
    cut --> previews[sreview-previews]
    previews --> review[Human review]

    review -->|corrections| cut
    review -->|approve| transcode[sreview-transcode]
    transcode --> upload[sreview-upload]
    upload --> output[Published output]

    db -.-> dispatch
```

The diagram shows the logical flow; the dispatcher starts each job by
reading the database. The review branch is the only step that needs a
person. The quickstart's lab configuration uses `sreview-skip` for the
optional stages after transcoding, so it stops at the output file and a
`done` talk.

### Import

`sreview-import` reads a schedule format and synchronizes events, rooms,
tracks, speakers, and talks into the database. It is idempotent when the
parser provides stable upstream IDs: importing the same schedule again updates
existing talks, tracks, and speakers instead of duplicating them. Stable
upstream IDs are what make that possible.

!!! bug "YAML speaker IDs are ignored"

    The YAML parser does not currently expose a speaker `id`, so each import
    inserts a new speaker row even when the name and email are unchanged. The
    talk's speaker links remain correct, but the `speakers` table grows.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/29)

The schedule is the source of truth for **when** a talk happened and for
its metadata. The recording system's clock and the schedule must agree, or
detection will associate the wrong file or no file at all.

### Detect

`sreview-detect` scans the input collection, probes each raw file for its
length, parses the filename into a room and a start time, and stores its
metadata in the `raw_files` table. It then compares the raw file's time
range with talk time ranges.

A talk does not move forward until enough raw-file time covers its scheduled
window. If a talk is scheduled outside the raw file's time range, it stays in
`waiting_for_files`.

### Cut

`sreview-cut` extracts the talk's main fragment and the twenty minutes
before and after it as pre and post fragments. It uses stream copy where it
can, so cutting does not re-encode the video. It also normalizes the audio.
The output lives in the intermediate collection.

The pre and post fragments are there for the reviewer: if the main cut
starts too late or ends too early, the reviewer can look at the context.

### Preview

`sreview-previews` makes the cut playable in a browser. If the codecs are
already HTML5-compatible, it can copy them into an MP4 or WebM container;
if they are not, it transcodes to a preview profile. The preview is what
the reviewer watches.

### Review

The web interface shows the main preview, the context previews, and the
review form. The reviewer can:

- approve the cut for release;
- submit start, end, audio-offset, or audio-channel corrections, which
  sends the talk back for a re-cut;
- mark the talk as broken or as needing work;
- reset the corrections and start again.

SReview requires at least one correction round before release. The
quickstart walks through that first round explicitly.

### Transcode

`sreview-transcode` adds opening and closing credits, optional apology
slides, and metadata, and encodes the result using the configured output
profiles. This is the expensive step. The output collection now contains
the files that can be published.

### Publish

`sreview-upload` runs the configured upload or sync actions and can clean
up intermediate files. A deployment may instead stop after transcoding
and use a separate publishing pipeline. The quickstart's lab skips this
step.

## The components

SReview has a small number of moving parts:

| Component | Role |
|---|---|
| **PostgreSQL database** | The coordination point. It stores events, rooms, tracks, speakers, talks, raw-file metadata, corrections, users, state, and progress. |
| **Web interface** | A Mojolicious application for human review, administration, and the released metadata endpoint. |
| **Backend scripts** | `sreview-import`, `sreview-detect`, `sreview-cut`, `sreview-previews`, `sreview-transcode`, `sreview-upload`, and the other per-state tools. |
| **Dispatcher** | `sreview-dispatch` watches the database and starts the script for the current state. It can use a Distributed Resource Manager, or run jobs directly as the quickstart does. |

The database is the shared coordination point. The web interface does not
call the cutting or transcoding code directly; it updates the database, and
the dispatcher picks up the new work. That is why a talk can sit in a state
with progress `waiting` until a dispatcher runs.

The state and progress machines are documented in the
[state machine reference](../reference/state-machine.md). The important
distinction for now is:

- **state** says where the talk is in the pipeline;
- **progress** says whether the current job is waiting, scheduled,
  running, done, or failed.

## The running example

Otto organises a two-room conference. Anne runs SReview on one host. Sammy
has a talk in the main room. Vera reviews talks for the event team.

In the quickstart lab, the event is `testevent`, the room is `main`, and
the talk is **A quickstart talk**. The later tutorial chapters add the
second room, a few more talks, and one recording that needs a correction.
The pipeline is the same at one room or ten; the difference is the amount
of review work and the storage.

## Exercise: map one conference

Otto's event has:

- two rooms, `main` and `workshop`;
- a schedule with four talks;
- continuously recorded files per room;
- one talk that starts ten minutes late;
- one recording that is missing entirely.

Without running any commands, write down:

1. Which SReview input is the schedule, and which input is the raw files.
2. Which component turns the filename into a room and a start time.
3. Why the late talk may still be found, and why the missing raw file's
   talk stays waiting.
4. What a reviewer might correct for the late talk.
5. What the output collection contains after a successful transcode.

There is no single required format for the answer. The point is to connect
each item to the component that handles it.

## Checkpoint

You can explain, in your own words:

- the difference between a talk and a raw file (recording), and what the
  `raw_files` table stores;
- why the database is the coordination point;
- what `sreview-detect`, `sreview-cut`, and `sreview-previews` each produce;
- the difference between a talk state and job progress;
- why a reviewer's corrections cause a re-cut;
- which steps the quickstart lab skips after transcoding.

If any answer is unclear, reread the vocabulary table and the pipeline
section before continuing.

## If it went wrong

This chapter has no commands, so there is no runtime failure to fix. If the
terms are still unclear:

- read the [architecture overview](../reference/concepts/architecture.md) for a shorter
  component-by-component description;
- read the [state machine reference](../reference/state-machine.md) for the
  full state list and transitions;
- run the [Docker quickstart](../quickstart/docker.md) and watch the same
  pipeline happen with one talk.

## What you learned

- SReview connects a schedule, raw recordings, and human review.
- The database is the shared state; the web interface and backend scripts
  communicate through it.
- Detection finds recordings; cutting extracts the talk and context;
  previews make the cut reviewable; transcoding produces the final output.
- A talk's **state** and its job's **progress** are different things.
- The quickstart is this pipeline with one synthetic talk and the optional
  post-transcode stages skipped.

## Next

[Chapter 2: Set up a lab](02-lab-setup.md) creates the lab that the
hands-on chapters use. The [Docker quickstart](../quickstart/docker.md) is
the same tested environment; use it if you want to run the pipeline before
continuing.
