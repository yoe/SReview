# Paths and storage configuration

**Audience:** administrators who choose where SReview stores input,
intermediate, and output files.

SReview never opens a media path directly. Each collection has a base location
and an access method. The relative names inside the collection are what every
host and every component must agree on. For a tested multi-host NFS setup, see
[Configure shared NFS storage](../../how-to/nfs-storage.md).

## Collections and base locations

| Option | Collection | Default |
|---|---|---|
| `inputglob` | `input` | `/srv/sreview/incoming/*/*/*` |
| `pubdir` | `intermediate` | `/srv/sreview/web/public` |
| `outputdir` | `output` | `/srv/sreview/output` |

The input collection is special: `inputglob` is a glob pattern (or a bucket
name for S3), and its collection root is derived from the text before the
first `*`. See
[how inputglob becomes the collection root](../files/index.md#how-inputglob-becomes-the-collection-root).

For per-talk sizing of the intermediate and output collections, see
[Storage sizing](../deployment/storage-sizing.md).

For `direct`, `SFTP`, `HTTP`, and `HTTP::nginx::JSON`, the collection root is
the configured base path or URL. For S3, use the bucket name as the base.

## Access methods

```perl
$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
};
```

Valid values:

- `direct`
- `S3`
- `SFTP`
- `HTTP`
- `HTTP::nginx::JSON`

The value is case-sensitive. A missing key is an error; SReview does not fall
back silently.

Implementations may differ per host as long as relative names match. For
example, a detector can list input through `HTTP::nginx::JSON`, while an
encoder reads the same files through `direct`.

`HTTP` and `HTTP::nginx::JSON` are read-only and unsuitable for output.

## S3 configuration

```perl
$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'S3',
};
$s3_access_config = {
    default => {
        aws_access_key_id => '...',
        aws_secret_access_key => '...',
    },
    'videos-output' => {
        # bucket-specific options
    },
};
```

`Net::Amazon::S3` options can be supplied per bucket; missing buckets use
`default`. Credentials may also come from the environment variables that the
module supports.

For an S3 input collection, set `inputglob` to the bucket name. Multipass logs
are not stored as collection objects. For bucket layout, credentials, and a
tested end-to-end setup, see
[Configure S3-compatible object storage](../../how-to/s3-storage.md).

## SFTP configuration

```perl
$accessmethods = {
    input => 'SFTP',
    intermediate => 'direct',
    output => 'direct',
};
$sftp_access_config = {
    default => {
        username => 'sreview',
        # Net::SSH2 auth arguments
    },
};
```

The configuration is keyed by host, with `default` as a fallback. SFTP is
alpha quality; do not rely on it for production.

## Temporary directories

```perl
$workdir = '/var/tmp';
$script_output = '/srv/sreview/script-output';
```

- `workdir` is local scratch space for media commands. Put it on fast local
  disk and give it enough room for cuts and transcodes.
- `script_output` holds per-job stdout and stderr files written by the default
  `state_actions`.

Both directories are host-local concerns; other components do not need the
same values, although they must be writable by the `sreview` user.

S3, SFTP, and HTTP input access also download collection objects into
`workdir` before processing. Size `workdir` for those downloads as well as for
cut and transcode output. For a sizing method based on the files
`sreview-cut` writes, see
[Storage sizing](../deployment/storage-sizing.md#workdir).

## Extra collections

```perl
$extra_collections = {
    publish => '/srv/sreview/publish',
};
$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
    publish => 'direct',
};
```

Extra collections are used by `sreview-copy`, injection targets, and other
commands. Each name needs both an `extra_collections` base and an
`accessmethods` entry.

`pub` is an alias for the intermediate collection used by `sreview-copy`; the
access-method key remains `intermediate`.

## Serving review media

```perl
$vid_prefix = '/video';
```

`vid_prefix` is the URL prefix added to intermediate-file paths on review
pages. It does not make SReview serve or proxy the files.

| Arrangement | `vid_prefix` |
|---|---|
| Web application serves `pubdir` at the site root | empty string |
| Reverse proxy maps `/video/` to `pubdir/` | `/video` |
| Separate media host or CDN | full base URL |

Do not add a trailing slash. If the value contains a host, the web
application adds that host to its CSP `media-src` directive.

`finalhosts` adds extra hosts to the final-review CSP. It does not control
`vid_prefix`.

## Permissions

Use a consistent `sreview` user and group, or matching numeric UID/GID:

- input: readable by detection and encoders;
- intermediate: writable by cut, preview, transcode, and upload;
- output: writable by transcode/upload and readable by publishing tools;
- `workdir`: writable by the user running media commands;
- `script_output`: writable by the dispatcher.

A `direct` mount can be provided by sshfs or another FUSE filesystem. Prefer
an explicit collection implementation where one exists, because FUSE may
fetch more data than SReview needs.

## Capacity

The intermediate collection grows fastest: cut fragments, previews, three
audio formats, credit images, and temporary files. Plan cleanup and
monitoring for it before the event.

S3 and SFTP move the growth to the remote side, but `workdir` still needs
local space for downloads and encoding.

## Examples

### Single host, direct storage

```perl
$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
$workdir = '/var/tmp';
$vid_prefix = '';
```

### Shared NFS storage

```perl
$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
};
```

### S3 output

```perl
$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'S3',
};
$outputdir = 'videos-output';
$output_profiles = ['webm'];
```

## Common failures

- **A component cannot find a file.** Check the collection base and relative
  name, not only the absolute path.
- **A different host uses a different implementation and cannot find the
  file.** Ensure both derive the same relative name.
- **S3 input lists the wrong objects.** Set `inputglob` to the bucket name and
  put any prefix in the object keys.
- **Review videos return 404.** Check `pubdir`, `vid_prefix`, and the proxy
  mapping.
- **Uploads fail.** Check the output collection, `accessmethods`, credentials,
  and free space.
- **Workers fill local disk.** Check `workdir`, not only the shared
  collections.
- **A new collection is rejected.** Add it to both `extra_collections` and
  `accessmethods`.

## See also

- [Files and collections](../files/index.md)
- [Storage layouts](../deployment/storage-layouts.md)
- [Reverse proxy](../deployment/reverse-proxy.md)
- [Cleanup and removal](../media-processing/cleanup.md)
- [Configuration options](all-options.md)
