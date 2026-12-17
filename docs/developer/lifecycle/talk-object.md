# The talk object and path model

**Audience:** developers who work with talk data or file paths.

`SReview::Talk` is the object-oriented interface to a talk's database row and
the data around it. It loads schedule metadata, review state, speakers,
corrections, flags, and path information. This page describes the object, its
lazy loading, and the different paths it exposes.

!!! note "Not yet the only database access path"

    `SReview::Talk` is not used for all database access at this time. Several
    state scripts still contain bare SQL queries. The eventual goal is for all
    state scripts to access the database through `SReview::Talk`. That is not
    possible for every current case yet, but changes should move in that
    direction: prefer an existing `SReview::Talk` method, and avoid adding new
    direct SQL where the object already provides the data.

For the correction and flag data itself, see
[corrections, flags, and active stream](corrections-and-flags.md).

## Loading a talk

The normal constructors are:

```perl
use SReview::Talk;

my $talk = SReview::Talk->new(talkid => 1);
my $same = SReview::Talk->by_nonce($talk->nonce);
my $also = SReview::Talk->by_slug('talk-slug', $event_id);
```

`by_nonce` looks up the talk by its review nonce. `by_slug` looks up by slug;
the event ID is optional, but without it the slug must be unique in the
database. Both methods die if no matching row exists.

The object loads most of its data lazily. `pathinfo` is an internal query that
fetches the talk, event, room, and track data in one row. Accessors such as
`title`, `eventname`, `room`, `date`, and `slug` read from that cached result.
The query also builds `finaldir` from `outputdir` and `output_subdirs`.

Do not use `pathinfo` directly in new code. Use the named accessors so the
query and its fields can change without affecting callers.

## Lazy values and reloading

Most properties are lazy and cached for the lifetime of the object:

- schedule data loaded through `pathinfo`;
- `state` and `progress`;
- `flags` and `active_stream`;
- corrections and speakers;
- corrected times, fragments, and output URLs.

A property is read from the database the first time it is accessed. Later
changes in the database are not visible on that object unless the property is
cleared or the talk is loaded again. This matters after a state action, a
review submission, or an administrator edit changes the row. Reload with a new
`SReview::Talk->new(...)` before reading changed values.

Methods such as `set_state`, `state_done`, and `done_correcting` write to the
database, but they do not necessarily update every cached attribute on the
object. Reload when the next decision depends on the new database value.

## Core properties

| Property | Meaning |
|---|---|
| `talkid` | Database ID of the talk. |
| `slug` | Short stable name used in output paths and event URLs. |
| `nonce` | Review capability and source of the intermediate path. |
| `title`, `subtitle`, `description` | Talk metadata. |
| `eventname`, `event_output` | Event display and output names. |
| `room`, `roomid` | Room name and database ID. |
| `track_name` | Track name, or `undef` when the talk has no track. |
| `date`, `readable_date` | Scheduled date and a human-readable form. |
| `corrected_times` | Start and end times with stored corrections applied. |
| `scheduled_length` | Scheduled duration in seconds. |
| `state`, `progress` | State and progress enum objects. |
| `flags`, `active_stream` | Per-talk flags and selected recording stream. |
| `apology`, `comment`, `first_comment` | Apology note and stored comments. |
| `speakers`, `speakerlist` | Formatted speaker string and array of names. |
| `extra_data` | Decoded JSON data imported from the schedule. |
| `eventurl` | Event-site URL when `eventurl_format` is configured. |
| `preview_exten` | Configured preview file extension. |
| `output_video_urls` | Published output URLs when configured. |

!!! note "Nonce is not a cryptographic nonce"

    In SReview, `nonce` is a stable random identifier used in review,
    final-review, and injection URLs. It is not a cryptographic nonce and it
    is not a one-time token. It remains valid for the talk's lifetime and is
    also the source of the intermediate path.

`get_metadata` renders the configured `metadata_templates` with the talk and
configuration and returns a hash for the output metadata.

## The path model

SReview has several path-like values for a talk. They are not interchangeable.

### `relative_name`

`relative_name` is the nonce-based path used for intermediate files. It is
built from the talk nonce and the corrections serial:

```text
<first nonce character>/<next two nonce characters>/<rest of nonce>/<serial>
```

For example:

```text
6/39/06875edc282b89ca86bbe176c5ca899046b7d2cf5304fdd13b2e50efa476a/0
```

If the talk is in state `broken` and the serial is greater than zero, the
serial component is reduced by one. That keeps the broken talk's intermediate
files separate from the last reviewed round.

`relative_name` is a collection-relative name. Join it to the intermediate
collection root through the Files API; do not treat it as an absolute path.

### `workdir`

`SReview::Talk->workdir` is:

```text
<pubdir>/<relative_name>
```

This is the per-talk intermediate directory. It is not the `workdir`
configuration option, which is a temporary working directory for media
commands. Use the object's `workdir` for the talk's intermediate files and the
configuration's `workdir` for temporary downloads and encoder scratch space.

### `outname`

`outname` is:

```text
<talk workdir>/<slug>
```

It combines the per-talk work directory with the slug. It is not the
published output file. New code should use `relative_name` with an explicit
file name, such as `$talk->relative_name . "/main.mkv"`.

### `finaldir`

`finaldir` is the output directory for the talk. It starts with `outputdir`
and appends each configured `output_subdirs` field. The default is:

```text
<outputdir>/<event>/<room>/<date>
```

If `output_subdirs` names a field that the talk row does not provide,
SReview skips that component and prints a warning. `finaldir` is a directory,
not a file. The output file name is the talk slug plus the output profile
extension, inside that directory.

`event_output` uses the event's configured output name when it has one, or a
sanitised event name with non-alphanumeric characters replaced by hyphens.

## Accessing files

`relative_name`, `workdir`, `outname`, and `finaldir` are not permission to
open a filesystem path directly. Use `SReview::Files::Factory` and the
collection and file objects it returns:

```perl
my $intermediate = SReview::Files::Factory->create(
    'intermediate',
    $config->get('pubdir'),
);
my $main = $intermediate->get_file(
    relname => $talk->relative_name . '/main.mkv',
);
my $local_path = $main->filename;
```

`filename` is the local path you may pass to a media tool. For a remote
backend it may be a downloaded temporary file. Write through `add_file` and
`store_file`; do not construct paths under `pubdir` or `outputdir`.

See [Files and collections](../../reference/files/index.md) and the
[state action recipe](../extension-recipes.md#use-the-files-api-never-direct-paths).

## Example

This example prints the main path values for a talk:

```perl
use SReview::Config::Common;
use SReview::Talk;

my $talk = SReview::Talk->new(talkid => 1);

print "title: ", $talk->title, "\n";
print "relative_name: ", $talk->relative_name, "\n";
print "workdir: ", $talk->workdir, "\n";
print "finaldir: ", $talk->finaldir, "\n";
print "eventurl: ", $talk->eventurl, "\n";
print "speakers: ", scalar(@{$talk->speakerlist}), "\n";
```

Run the talk tests against a disposable database:

```bash
createdb sreview-test
perl -Ilib scripts/sreview-config --action=initdb \
  --set="dbistring=dbi:Pg:dbname=sreview-test"
SREVIEWTEST_DB=sreview-test prove -lv t/090-talk.t
```

## Caveats

- Lazy properties are cached. Reload the talk after another process changes
  the row.
- `relative_name` is intermediate storage, not the published output path.
- The serial changes `relative_name`; broken talks use the previous serial.
- `SReview::Talk->workdir` is not the `workdir` configuration option.
- `finaldir` depends on `output_subdirs`; changing that configuration changes
  where new output is written.
- `eventurl` and `output_video_urls` are empty unless their format settings
  are configured.
- Use the Files API for all file access.
- Prefer `SReview::Talk` methods over new direct SQL. Some existing state
  scripts still use bare queries, but new work should not add more without a
  reason.

## See also

- [Architecture and module map](../architecture.md)
- [Corrections, flags, and active stream](corrections-and-flags.md)
- [State machine](../../reference/state-machine.md)
- [Files and collections](../../reference/files/index.md)
- [Transcoding and publishing](../../reference/media-processing/index.md)
- [`sreview-upload`](../../reference/cli/sreview-upload.md)
- [Talk API reference](../internal-api/talk/index.md)
- [Talk state enum](../internal-api/talk/state.md)
- [Progress enum](../internal-api/talk/progress.md)
- [Internal API overview](../internal-api/index.md)
