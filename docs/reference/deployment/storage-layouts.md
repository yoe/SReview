# Storage layouts

**Audience:** administrators who choose where the input, intermediate, output,
and database data live, especially when SReview runs on more than one host.

SReview accesses media only through its collection API. A collection is a
named base location plus an access method. The same relative file name must
resolve for every component that reads or writes it.

## Collections

| Collection | Configuration | Contents |
|---|---|---|
| `input` | `inputglob` | Raw recordings as they arrive. |
| `intermediate` | `pubdir` | Cut fragments, previews, audio samples, credit images, and temporary files used by review. |
| `output` | `outputdir` | Final transcoded files, and multipass logs with `direct` access. |

`accessmethods` selects the backend per collection: `direct`, `S3`, `SFTP`,
`HTTP`, or `HTTP::nginx::JSON`. Extra collections are defined in
`extra_collections` and selected by name.

See [files and collections](../files/index.md) for the access implementations
and relative path rules.

## Single host

The simplest layout keeps everything on one machine:

```perl
$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
$workdir = '/var/tmp';

$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
};
```

Use a local scratch filesystem for `workdir` when possible. Cutting,
normalization, and transcoding create substantial temporary data there.

## Shared filesystem

NFS or another shared mount is the usual multi-host layout. Every process
that accesses the collections must see the same paths and relative names:

```perl
$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
```

Requirements:

- the same mount points and relative paths for every process;
- a consistent `sreview` user and group, or matching numeric UID/GID;
- write permission on the intermediate and output collections for the user
  running media commands;
- read permission on the input collection for detection and encoding;
- read access to `pubdir` for the web application.

For a tested export and mount recipe, see
[Configure shared NFS storage](../../how-to/nfs-storage.md).

With `direct`, multipass logs and other sidecar files are written beside the
output and remain visible to every process. With S3 or SFTP, they are not
stored in the collection.

A `direct` mount can be provided by the operating system, for example with
sshfs. This works, but an explicit collection implementation is preferable
where one exists: a FUSE mount may download more data than SReview actually
needs, while the collection implementation knows which files are requested.

Each component's `inputglob` must derive the same relative names, even when
components use different input implementations. For `direct`, SFTP, HTTP, and
`HTTP::nginx::JSON`, the collection root is the text before the first `*`.
S3 takes the bucket name instead. See
[how inputglob becomes the collection root](../files/index.md#how-inputglob-becomes-the-collection-root).

## Object storage

S3 can hold the input, intermediate, or output collection. For the input
collection, set `inputglob` to the bucket name; S3 does not expand globs. For
the bucket setup, relative keys, and tested commands, see
[Configure S3-compatible object storage](../../how-to/s3-storage.md).

```perl
$accessmethods = {
    input => 'S3',
    intermediate => 'S3',
    output => 'S3',
};
$s3_access_config = {
    default => {
        aws_access_key_id => '...',
        aws_secret_access_key => '...',
    },
};
```

Things to plan for:

- listing large buckets can be slow and expensive;
- media-processing commands download inputs to local temporary storage and upload outputs;
- multipass logs are not created as collection objects;
- the review page needs a public URL or CDN endpoint for `vid_prefix`;
- the publishing step may need a separate upload destination.

SFTP is also supported but is alpha quality; do not rely on it for production.

## Access requirements by software

| Software | Reads | Writes | Notes |
|---|---|---|---|
| `sreview-detect` | Input | Database | Needs directory listing on the input collection. |
| `sreview-import` | Schedule source | Database | No media access. |
| `sreview-dispatch` | Database | `script_output` | Runs or submits the state commands. |
| Media-processing commands | Input, intermediate | Intermediate, output, `workdir` | `sreview-cut`, `sreview-previews`, `sreview-transcode`, `sreview-notranscode`, `sreview-upload`, `sreview-inject`, and `sreview-transcribe`. The most storage-intensive role. |
| `sreview-web` | Database, intermediate | Session cookie | Serves or links preview files; final videos use `output_video_url_format`. |
| Publishing/upload commands | Output | External destination | May run alongside media processing or separately. |

`sreview-dispatch` itself needs only the database and `script_output`; the
commands it runs need the media collections. `sreview-reply` needs only the
database.

## Configuration consistency

Components need configuration that describes the same logical data, but they
do not need identical configuration files.

These must agree:

- the database connection must point at the same database;
- the input, intermediate, and output collections must refer to the same
  logical data and expose the same relative names;
- `output_profiles`, `output_subdirs`, and `extra_profiles` must agree for
  components that produce or consume the same output files;
- components that render templates must use the same template content:
  credit templates and `template_format` for `sreview-transcode`,
  `sreview-titles`, and web credit previews; email body and subject templates
  for `sreview-notify`; metadata templates for transcoding; and any other
  configured template files. The configured paths or URLs may differ, but
  they must refer to the same templates.

These may differ between components or hosts:

- the actual collection paths or URLs and their `accessmethods`, as long as
  the relative names match;
- `workdir`, which is local temporary storage and can be different on every
  host;
- `event`: only `sreview-dispatch` and `sreview-web` read this. It must match
  between those two, but other components do not need it;
- `state_actions` and scheduler settings: only `sreview-dispatch` reads these,
  so other components do not need to agree on them.

A component that derives a different relative name cannot use the files
another component produced.

## Capacity planning

The intermediate collection is usually the largest and fastest-growing:

- cut `main`, `pre`, and `post` fragments;
- preview copies;
- three audio formats per channel;
- credit images;
- temporary and fixup files.

Plan cleanup and retention. The output collection grows more slowly but must
be backed up or published. PostgreSQL needs its own space and backup.

For a per-talk estimate covering cut output, previews, output profiles, and
`cleanup` retention, see [Storage sizing](storage-sizing.md).

With `direct`, multipass logs add a small amount per output file. With S3 or
SFTP, plan for object-store growth instead.

## Publishing and serving

Keep serving and publishing separate:

- `vid_prefix` and the web server expose the **intermediate** collection for
  review;
- `/released`, upload actions, and the archive expose the **output**
  collection.

Serving the intermediate collection does not publish the final videos. Use
`outputdir`, upload actions, or an object-store/CDN endpoint for the final
files.

## Backup

Back up at least:

- the PostgreSQL database;
- the output collection;
- templates, configuration, and schedule sources.

The input collection is usually kept by the recording system. The
intermediate collection can be regenerated from the raw files, at the cost of
re-running the pipeline.

## Common failures

- **Files are visible to one component but missing in another.** Check the
  mounts available to that software, its relative paths, and its
  `accessmethods`.
- **Permission denied on the intermediate or output collection.** Check the
  `sreview` UID/GID and the write permissions for the user running that
  software.
- **A media-processing command cannot find its input.** Check the input
  collection mount available to that software and the `inputglob` base path.
- **S3 listing is slow or expensive.** Narrow the bucket scope and avoid
  repeated full listings.
- **Multipass logs are missing from S3/SFTP.** They are only stored as files
  with `direct` access.
- **Review videos do not load.** Check `vid_prefix` and the web server or CDN
  mapping.
- **Storage fills up.** Check cleanup, preview retention, multipass logs, and
  temporary files under `workdir`.
- **Components disagree about output names.** Synchronize
  `output_profiles`, `output_subdirs`, and `extra_profiles`.

## See also

- [Move a collection](../../how-to/move-collection.md)
- [Files and collections](../files/index.md)
- [Storage sizing](storage-sizing.md)
- [Reverse proxy](reverse-proxy.md)
- [Systemd services and cron](systemd.md)
- [Grid Engine](gridengine.md)
- [Cleanup and removal](../media-processing/cleanup.md)
- [Configuration options](../configuration/all-options.md)
