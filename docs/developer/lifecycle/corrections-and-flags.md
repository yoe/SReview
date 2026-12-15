# Corrections, flags, and active stream

**Audience:** developers who change how review decisions, per-talk flags, or
recording streams affect the pipeline.

This page describes the data behind corrections, flags, and
`talks.active_stream`, and the `SReview::Talk` methods that read and write
them. For the reviewer-facing decisions, see
[Review troubleshooting](../../reference/web-ui/review-troubleshooting.md).

## Correction storage

Corrections live in the `corrections` table. Each row has a talk, a property,
and a value:

```sql
SELECT p.name, c.property_value
FROM corrections c
JOIN properties p ON p.id = c.property
WHERE c.talk = <talkid>;
```

The primary key is `(talk, property)`, so a talk has at most one current value
for each property. The `properties` table supplies the names, including
`offset_start`, `offset_end`, `offset_audio`, `audio_channel`, `length_adj`,
and `serial`.

`SReview::Talk->corrections` is a lazy hash of the current values. Loading it
fills four numeric properties with `0` when they are absent:

- `offset_start`
- `length_adj`
- `offset_audio`
- `audio_channel`

`serial` is not defaulted; it is only present after a review round has stored
it.

The hash has handles for the common operations:

| Method | Effect |
|---|---|
| `has_correction($name)` | Whether the property is present in the hash. |
| `set_correction($name, $value)` | Replace the value in memory. |
| `clear_correction($name)` | Remove the value from the hash. |
| `correction_pairs` | Return the current key/value pairs. |
| `add_correction($name, $value)` | Add a number to an existing numeric value, or set it when absent. |

`add_correction` is what the review controller uses for cumulative start,
end, and audio offsets. `set_correction` replaces a value instead.

None of these methods write to the database. They change the in-memory hash
until `done_correcting` is called. In particular, `clear_correction` removes
a key from the hash; it does not delete an existing correction row. There is
no per-property delete path in the current API. The review reset path calls
`reset_corrections`, which deletes all non-serial correction rows.

## Committing corrections

`done_correcting` is the commit point for review changes. It:

1. increments the `serial` correction;
2. computes `length_adj` as `offset_end - offset_start`;
3. writes every correction pair to the database;
4. records the comment in `commentlog` when one is set;
5. writes the apology note, flags, and active stream when they have been
   loaded or changed.

The `corrections` table has a `BEFORE INSERT` trigger,
`corr_redirect_conflict`. Because `(talk, property)` is unique, inserting a
correction that already exists updates the existing row and suppresses the
insert. That is why `done_correcting` can use the same insert path for a
first review and a later review round.

`done_correcting` does not change the talk state or progress. The review
controller sets those separately.

### The serial

`serial` is the review-round counter. It appears in
`SReview::Talk->relative_name`, which builds the nonce-based path used for
intermediate and output files:

```text
<nonce first character>/<next two characters>/<rest of nonce>/<serial>
```

The review form also sends the serial it was rendered with. If the stored
serial has changed, the controller rejects the submission as stale. Treat the
serial as review metadata; do not set it by hand.

The correction values are current state, not a history. If a reviewer changes
a start offset twice, the second submission adds to the first; it does not
preserve the earlier value. Comments have a history in `commentlog`; numeric
corrections do not.

## Reading corrected times and fragments

`corrected_times` queries the stored correction rows directly. Changes made
with `set_correction` or `add_correction` are not visible to it until
`done_correcting` writes them.

The fragment methods (`video_fragments`, `video_gaps`, `pre_window_length`,
and `avs_video_fragments`) use the object's corrections hash. On a freshly
loaded talk that matches the stored rows, but after in-memory changes the hash
may not match the database, and `length_adj` is only recomputed by
`done_correcting`. Call `done_correcting` and reload the talk before relying
on either the corrected times or the fragments.

`corrected_times` applies:

- `offset_start` to move the start time;
- `length_adj` to change the duration.

Because `done_correcting` computes `length_adj` from `offset_end` and
`offset_start`, an end correction appears as a length change in the stored
data.

`video_fragments` and `video_gaps` use the same `offset_start` and
`length_adj` values through the `adjusted_raw_talks` database function.
`sreview-cut` uses those fragments to choose the parts of the raw recordings
to cut. See [Cutting and fragments](../../reference/media-processing/index.md)
and [`sreview-cut`](../../reference/cli/sreview-cut.md).

## Flags

`talks.flags` is a JSON object of boolean per-talk flags. SReview does not
keep a registry of flag names and does not limit which flags a talk can have.
Any boolean key is allowed; an administrator can add a local name for a local
workflow without changing SReview. Flags can be set through the schedule, the
REST API, or SQL; the overview edit dialog does not expose them.

`SReview::Talk` loads the flags lazily into a hash and provides:

| Method | Effect |
|---|---|
| `get_flag($name)` | Return a flag value. |
| `set_flag($name, 1)` | Set a flag in memory. |
| `delete_flag($name)` | Remove a flag from the hash. |

As with corrections, these methods change the in-memory hash. The schedule
importer writes flags directly when it creates or updates talks;
`done_correcting` writes the hash when the flags attribute has been loaded.

Some flag names have built-in meaning because code reads them. The dispatcher
can require or ignore flags through `dispatch_require_flags` and
`dispatch_ignore_flags`, and scripts read flags such as `is_injected`,
`can_inject`, `keep_audio`, and `manual_review`. These are conventions
interpreted by specific code paths, not an exhaustive allowlist. Search for
`get_flag` before reusing an existing name; other names are available for
your own dispatcher filters, scripts, and automation.

Flag values are booleans. Do not store objects or arrays in a flag; use
`talks.extra_data` for structured per-talk data.

## Active stream

`talks.active_stream` selects which stream of a room's recordings belongs to
the talk. The `raw_talks` view pairs talks with raw files only when their
streams match:

```text
talks.active_stream = raw_files.stream
```

`SReview::Talk->active_stream` reads the value lazily. It is a read-write
attribute; `done_correcting` writes it when the attribute has been set. A
different value changes which `raw_files` rows contribute to
`video_fragments`, so it changes what `sreview-cut` uses.

Changing the stream does not move or rename any files. It changes the
selection of existing raw files.

## Test the data changes

Use a disposable database and a temporary configuration. A minimal check is
to create a talk, set corrections, a flag, and a stream, then reload it:

```perl
use SReview::Config::Common;
use SReview::Talk;

my $talk = SReview::Talk->new(talkid => 1);
$talk->set_correction(offset_start => 5);
$talk->set_correction(offset_end => -2);
$talk->set_flag(demo_flag => 1);
$talk->active_stream('cam2');
$talk->done_correcting;

my $reloaded = SReview::Talk->new(talkid => 1);
print $reloaded->corrections->{serial}, "\n";
print $reloaded->get_flag('demo_flag') ? "flag set\n" : "flag unset\n";
print $reloaded->active_stream, "\n";
```

Verify that the serial advanced, `corrected_times` reflects the offsets, the
flag persists, and the active stream is stored. Then run the talk and
fragment tests:

```bash
createdb sreview-test
perl -Ilib scripts/sreview-config --action=initdb \
  --set="dbistring=dbi:Pg:dbname=sreview-test"
SREVIEWTEST_DB=sreview-test prove -lv t/090-talk.t t/091-fragments.t
```

`t/040-db.t` also exercises the database schema and migration path.

## Caveats

- Corrections are current values, not a history.
- `set_correction`, `add_correction`, `set_flag`, and `active_stream` do not
  write to the database until `done_correcting` runs.
- `corrected_times` and the fragment methods read stored rows, not the
  in-memory correction hash.
- The serial is used for stale-review detection and output paths; do not
  change it manually.
- Flags are booleans. Any boolean name is allowed; SReview does not limit the
  names or the number of flags. Use `talks.extra_data` for structured
  metadata.
- Some flag names have built-in behaviour. Check for existing readers before
  reusing a name.
- Changing `active_stream` changes which raw files are used, not the files
  themselves.

## See also

- [Review troubleshooting](../../reference/web-ui/review-troubleshooting.md)
- [Database schema](../../reference/database/schema.md)
- [State machine](../../reference/state-machine.md)
- [`sreview-cut`](../../reference/cli/sreview-cut.md)
- [Architecture and module map](../architecture.md)
- [The talk object and path model](talk-object.md)
- [Add a state action](../extension-recipes.md)
