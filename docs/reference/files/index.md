# Files and collections

**Audience:** administrators and integrators who configure storage or debug
missing media. For the runtime role of the collections, see
[Architecture and data model](../concepts/architecture.md).

SReview never opens a media path directly in the application code. Every
media file belongs to a collection, and each collection has an access
implementation selected by `accessmethods`. This layer allows a local
filesystem, NFS, S3, SFTP, and HTTP to coexist in one installation.

## 1. Required collections

| Collection | Configuration | Purpose |
|---|---|---|
| `input` | `inputglob` | Raw recordings as they arrive from the recording system. `sreview-detect` scans this collection. |
| `intermediate` | `pubdir` | Main, pre, and post fragments; preview videos; audio-channel files; credit images. The review page serves these files. |
| `output` | `outputdir` | Final transcoded output, plus multipass logs when the collection uses the `direct` access method. |

Two additional names are used by some commands:

- `pub` is an alias for the `intermediate` collection. `sreview-copy` accepts
  `pub`; the `accessmethods` key is still `intermediate`.
- Any other collection name must exist in both `extra_collections` and
  `accessmethods`. This is how injection and copy targets are defined.

The input collection is special: `inputglob` is a glob pattern (or an
equivalent prefix for a backend that cannot expand globs), not a directory
path. This is for historical reasons; it is the only collection defined by a
glob rather than a base path or URL. The other collections use their
configured value as a base path or base URL.

### How inputglob becomes the collection root

For `direct`, `SFTP`, `HTTP`, and `HTTP::nginx::JSON`, SReview derives the
collection root from the text before the first `*` in `inputglob` and strips
trailing slashes. That prefix is the base; everything after it is the
relative name stored in `raw_files.filename`.

For example:

```text
inputglob: /srv/sreview/incoming/*/*/*
root:      /srv/sreview/incoming
file:      /srv/sreview/incoming/main/2026-06-01/13:00:00.mp4
relname:   main/2026-06-01/13:00:00.mp4
```

`direct` expands the glob to enumerate files. `SFTP` and
`HTTP::nginx::JSON` do not expand it; they use the derived prefix as the
base and list recursively from there. Plain `HTTP` cannot list files at all,
so it is suitable for workers that already know the relative name, not for
detection.

### inputglob with S3

S3 has no glob support. Configure `inputglob` as the bucket name:

```perl
$inputglob = 'videos-bucket';
$accessmethods->{input} = 'S3';
```

S3 uses the bucket name as the collection root and object keys as relative
names. Do not use a filesystem glob or append a path below the bucket to
`inputglob`. If the object keys share a prefix, include that prefix in the
keys themselves; it then becomes part of the relative name.

### Mixed input implementations

Hosts may use different input implementations as long as they produce the
same relative names. For a file stored as
`main/2026-06-01/13:00:00.mp4`:

| Host role | Implementation | `inputglob` | Relative name |
|---|---|---|---|
| Detection | `HTTP::nginx::JSON` | `https://video.example.org/incoming/*/*/*` | `main/2026-06-01/13:00:00.mp4` |
| Encoder | `direct` | `/srv/sreview/incoming/*/*/*` | `main/2026-06-01/13:00:00.mp4` |
| Encoder | `S3` | `videos-bucket` | `main/2026-06-01/13:00:00.mp4` |
| Encoder | `SFTP` | `sftp://video.example.org/srv/sreview/incoming/*` | `main/2026-06-01/13:00:00.mp4` |

The paths in each backend differ, but the part after the collection root must
match. A host that derives a different relative name cannot find the raw file
recorded by detection.

The web interface serves the intermediate collection at the `vid_prefix`
URL prefix. It must be reachable over HTTP(S) by the reviewer's browser; see
[serving the intermediate collection](../concepts/architecture.md#serving-the-intermediate-collection).

## 2. Selecting access methods

`accessmethods` maps each collection name to a class suffix under
`SReview::Files::Collection::`:

```perl
$accessmethods = {
    input        => 'direct',
    intermediate => 'direct',
    output       => 'S3',
};
```

The value names are case-sensitive:

- `direct`
- `S3`
- `SFTP`
- `HTTP`
- `HTTP::nginx::JSON`

An implementation can differ per collection and per host. What must match is
the relative file name inside the collection. A `direct` mount can use a
different path on another host, and a host can use a different implementation
for the same collection. Each host then needs its own collection
configuration. For example, the host running `sreview-detect` can use
`HTTP::nginx::JSON` for the input collection to enumerate the directory,
while encoder workers use plain `HTTP` to fetch the same relative names.

A missing collection key is an error: `SReview::Files::Factory` refuses to
create that collection. This is deliberate; a typo in a collection name
should not silently fall back to local storage.

## 3. The access implementations

| Implementation | Read | Write | Listing | Intended use |
|---|---|---|---|---|
| `direct` | Yes | Yes | Yes | Local filesystems, NFS, or another shared mount. This is the tested tutorial path. |
| `S3` | Yes | Yes | Yes | S3-compatible object storage. Used in production and extensively tested in CI. |
| `SFTP` | Yes | Yes | Yes | An existing SSH file server. Alpha quality; do not rely on it for production. |
| `HTTP` | Yes | No | No | Fetching a known file from a plain HTTP URL. |
| `HTTP::nginx::JSON` | Yes | No | Yes | Reading an input directory through nginx's JSON autoindex format. |

### Direct

`direct` accesses files by filesystem path. It works for local disks and for
network filesystems such as NFS or sshfs. The input collection uses
`inputglob`; the other collections use their configured base paths.

`direct` writes as it goes: when a process creates an output file, the file
appears at its final path while it is being written. If that path is a live
web root, clients can see an incomplete file. Use an upload step or an atomic
publish if that matters.

A `direct` collection can also be used where the operating system provides
the connection, for example an sshfs mount. That works, but prefer an
explicit collection implementation when one exists for the filesystem. A
FUSE mount may fetch more data than SReview needs; an explicit collection
implementation only requests the files SReview actually asks for.

### S3

`S3` uses `Net::Amazon::S3` and the `s3_access_config` hash. The
implementation selects configuration by bucket name, with a `default` entry
as the fallback:

```perl
$s3_access_config = {
    default => {
        aws_access_key_id     => '...',
        aws_secret_access_key => '...',
    },
    'videos-bucket' => {
        # bucket-specific options
    },
};
```

The common credentials can also be supplied through
`SREVIEW_S3_DEFAULT_ACCESSKEY` and `SREVIEW_S3_DEFAULT_SECRETKEY`.

Listing an S3 collection enumerates bucket keys. Very large buckets can be
expensive to enumerate, so keep input and intermediate buckets scoped and
use lifecycle rules carefully. The S3 path is not exercised by the tutorial,
but it has production use and CI coverage. For a tested configuration, see
[Configure S3-compatible object storage](../../how-to/s3-storage.md).

### SFTP

`SFTP` uses `Net::SSH2` and `sftp_access_config`. The configuration is keyed by
the host in the collection URL, with a `default` fallback:

```perl
$sftp_access_config = {
    default => {
        username => 'sreview',
        # other Net::SSH2 auth arguments
    },
};
```

Files are downloaded to temporary storage for processing and uploaded back on
write. The implementation is alpha quality; do not rely on it for production
environments.

### HTTP

`HTTP` fetches a known file from a URL. It cannot enumerate a directory or
create files, and it is read-only. It is useful when another host already
knows the relative path and only needs to fetch the data.

`HTTP` is not an output backend. Use `S3`, `SFTP`, or `direct` for output.

### HTTP::nginx::JSON

`HTTP::nginx::JSON` extends the HTTP implementation with directory discovery
through an nginx JSON autoindex. It is read-only and intended for input
collections that need enumeration. It cannot create files, so it is not an
output backend.

## 4. Relative names and URLs

Collection APIs use a **relative name** (`relname`), never an absolute path.
The relative name is joined to the collection's base path or base URL. This is
what allows the same logical file to live at different paths or backends on
different hosts.

Typical shapes:

```text
input:        main/2026-06-01/13:00:00.mp4
intermediate: <nonce path>/<review serial>/main.mp4
output:       testevent/main/2026-06-01/quickstart-talk.webm
```

The intermediate path is based on the talk's `relative_name` (nonce and
review serial), not its slug. The output path is based on `output_subdirs`
(default event, room, and date) and the talk slug. The output path is what
`/released` and upload actions expose; the intermediate path is for review
only.

For the input collection, the relative name stored in `raw_files.filename`
is relative to the base derived from `inputglob`. For direct storage this is
usually the path below the input root. For remote storage it is the key or
path below the collection base.

`output_subdirs` can use the event ID, event name, event output name, room
name, room output name, date, and year. The exact fields and their output
layout are documented with
[`sreview-transcode`](../cli/sreview-transcode.md) and
[`sreview-upload`](../cli/sreview-upload.md).

## 5. Extra collections, injection, and copying

An extra collection needs two entries:

```perl
$extra_collections = {
    publish => '/srv/sreview/publish',
};
$accessmethods->{publish} = 'direct';

$inject_collection = 'input';
```

The `extra_collections` value is the collection's base path, bucket, or URL,
interpreted by the selected implementation. The `accessmethods` key must have
the same name. Injection can use `input`, `pub`, or an extra collection. `sreview-copy` can copy or move a single relative
file between any two collections without consulting or updating the database:

```bash
sreview-copy -i output -o publish -f testevent/main/2026-06-01/talk.webm
```

The destination keeps the source relative name unless `--targetname` is
given. `--move` deletes the source after `store_file` returns. A failed
destination write can currently remove the source without writing a
destination file; see
[Move a collection](../../how-to/move-collection.md). The `pub` name in
`sreview-copy` refers to the intermediate collection.

## 6. Publishing the output

The output collection is separate from the intermediate collection. SReview
may write the final files directly to a location that is already served, or
an upload action can copy them to a web server, CDN, or mirror. The
[`sreview-upload` reference](../cli/sreview-upload.md) documents
`upload_actions`, `sync_actions`, `remove_actions`, and `cleanup`.

If the final destination uses an upload protocol that a collection
implementation already supports, `upload_actions` can call
[`sreview-copy`](../cli/sreview-copy.md) to move the output file into an extra
collection. For example, archive.org offers an S3-compatible upload service.
An extra collection named `archive-org` can be configured with S3 parameters,
and the upload action can copy each output file from the output collection to
that collection:

```perl
$extra_collections = {
    'archive-org' => 'archive-org-bucket',
};
$accessmethods = {
    input        => 'direct',
    intermediate => 'direct',
    output       => 'direct',
    'archive-org' => 'S3',
};
$s3_access_config = {
    'archive-org-bucket' => {
        aws_access_key_id     => '...',
        aws_secret_access_key => '...',
    },
    default => {
        # credentials for other buckets, if needed
    },
};
$upload_actions = [
    [ 'sreview-copy', '-i', 'output', '-o', 'archive-org',
      '-f', '<%== $relative_file %>' ],
];
```

The S3 collection uses the value in `extra_collections` as its bucket name.
`$relative_file` is the output file's path inside the output collection,
including `output_subdirs` and the slug, so the archive copy keeps the same
layout. `sreview-upload` runs the action for each output profile and marks
the upload step done when the actions complete. `sreview-copy` only copies
file data; it does not update the database.

When the output is served from a different URL, `eventurl_format` determines
the published URL used by `/released` and the `publishing` check.
`published_headers` makes the dispatcher wait until that URL is actually
available. The intermediate collection and the output collection do not share
a `vid_prefix`; `vid_prefix` is only for review previews.

## Related reference

- [Add a state action](../../developer/extension-recipes.md#use-the-files-api-never-direct-paths)
- [Architecture and data model](../concepts/architecture.md)
- [Configuration reference](../configuration/all-options.md)
- [`sreview-detect`](../cli/sreview-detect.md)
- [`sreview-copy`](../cli/sreview-copy.md)
- [`sreview-upload`](../cli/sreview-upload.md)
- [`sreview-inject`](../cli/sreview-inject.md)
