# Configure S3-compatible object storage

**Goal:** store one or more of SReview's input, intermediate, or output
collections in S3-compatible buckets.

**Audience:** system administrators.

## When to use this

Use this when recordings, review media, or final output should live in object
storage instead of local disk or a shared filesystem. Object storage is useful
when several hosts process the same collection without NFS, or when a CDN
should serve the published videos.

For a shared POSIX filesystem, use
[Configure shared NFS storage](nfs-storage.md). For the collection model,
relative names, and access methods, see
[Storage layouts](../reference/deployment/storage-layouts.md) and
[Files and collections](../reference/files/index.md).

## Prerequisites

- An S3-compatible endpoint and one or more buckets.
- Credentials that can list, read, write, and delete objects in those buckets.
- The `libnet-amazon-s3-perl` package. It is installed with SReview.
- A working cut, preview, and transcode pipeline.
- Permission to edit `/etc/sreview/config.pm` and restart the SReview
  services.
- For review previews, a way to serve the intermediate bucket over HTTP(S).
  SReview links to `vid_prefix`; it does not proxy the bucket.

Back up the configuration before changing collection storage:

```bash
sudo cp /etc/sreview/config.pm /etc/sreview/config.pm.before-s3
```

## Steps

### 1. Choose the collections to move

Each collection can use a different access method. You can move only the
output collection, or move the input, intermediate, and output collections
together.

| Collection | Configuration value | Object keys |
|---|---|---|
| input | `inputglob` | Relative names that match `parse_re`, such as `main/2026-06-01/13:00:00.mp4` |
| intermediate | `pubdir` | Nonce-based review paths, such as `<nonce-path>/0/main.mkv` |
| output | `outputdir` | Paths built from `output_subdirs` and the talk slug, such as `testevent/main/2026-06-01/quickstart-talk.webm` |

Use a separate bucket for each collection. Separate buckets keep listings
scoped and let you apply different lifecycle and serving rules. Do not put a
bucket name inside the object keys; the bucket is the collection root.

### 2. Create the buckets and credentials

Create the buckets with your storage provider's console, CLI, or API. The
credentials need list, read, write, and delete permission. If a CDN or reverse
proxy will serve review previews, it also needs read access to the intermediate
bucket.

SReview stores the credentials in `/etc/sreview/config.pm`. Restrict that
file's permissions as you would for any other service credential.

### 3. Set the access methods and bucket names

Edit `/etc/sreview/config.pm`:

```perl
$accessmethods = {
    input        => 'S3',
    intermediate => 'S3',
    output       => 'S3',
};

$inputglob = 'sreview-input';
$pubdir = 'sreview-intermediate';
$outputdir = 'sreview-output';
```

These three values are bucket names, not paths or URLs. If you move only one
collection, keep the other access methods as `direct` and leave their paths
unchanged. For example, to store only the final output in S3:

```perl
$accessmethods = {
    input        => 'direct',
    intermediate => 'direct',
    output       => 'S3',
};

$outputdir = 'sreview-output';
```

For an S3 input collection, `inputglob` is only the bucket name. S3 cannot
expand a filesystem glob, so do not append `/*/*/*` or a path below the
bucket.

### 4. Configure the endpoint and credentials

Add an `s3_access_config` entry:

```perl
$s3_access_config = {
    default => {
        aws_access_key_id     => 'ACCESS_KEY',
        aws_secret_access_key => 'SECRET_KEY',
    },
};
```

The `default` entry applies to every bucket without a bucket-specific entry.
To use different credentials for one bucket, add a key with that bucket name:

```perl
$s3_access_config = {
    default => {
        aws_access_key_id     => 'DEFAULT_ACCESS_KEY',
        aws_secret_access_key => 'DEFAULT_SECRET_KEY',
    },
    'sreview-output' => {
        aws_access_key_id     => 'OUTPUT_ACCESS_KEY',
        aws_secret_access_key => 'OUTPUT_SECRET_KEY',
    },
};
```

For AWS, the default endpoint settings are correct. For another
S3-compatible service, add the options that service needs:

```perl
$s3_access_config = {
    default => {
        aws_access_key_id     => 'ACCESS_KEY',
        aws_secret_access_key => 'SECRET_KEY',
        host                  => 's3.example.org:9000',
        secure                => 0,
        use_virtual_host      => 0,
    },
};
```

Any option accepted by `Net::Amazon::S3->new` can go in the entry. `host` may
include a port. `use_virtual_host => 0` selects path-style bucket URLs, which
local S3-compatible endpoints commonly require. `secure => 0` disables TLS;
use it only for a trusted local test endpoint. Use `secure => 1` or omit it for
a production endpoint with TLS.

### 5. Restart the services that read the configuration

Each command reads the configuration when it starts. Restart the long-running
services after editing the file:

```bash
sudo systemctl restart sreview-web sreview-dispatch
```

Commands started by cron or a scheduler pick up the new configuration on their
next run. Every host that reads or writes a collection must resolve the same
relative names. Hosts may use different access methods for the same
collection; when several hosts use S3, point them at the same bucket and use
the same object keys.

### 6. Put recordings in the input bucket

This step applies only when the input collection uses S3. Upload each raw
recording with a key that is relative to the bucket. The key must contain the
room, date, and time that `parse_re` expects. For example, put the recording
for the `main` room at:

```text
main/2026-06-01/13:00:00.mp4
```

Do not upload it as `sreview-input/main/2026-06-01/13:00:00.mp4`; the bucket
name is already the collection root. Then run detection:

```bash
sudo -u sreview sreview-detect --verbose
```

A successful run reports the collection and the new object, for example:

```text
searching collection at sreview-input, accessing for files using SReview::Files::Access::S3

found sreview-input/main/2026-06-01/13:00:00.mp4 ...passes regex ...is new... stored
done
```

### 7. Run the media pipeline

Set the talk to the appropriate state through the overview, or run the command
directly for a test:

```bash
sudo -u sreview sreview-cut 1
sudo -u sreview sreview-previews 1
sudo -u sreview sreview-transcode 1
```

With an S3 input collection, `sreview-cut` downloads the raw object into
`workdir` before processing it. With an S3 intermediate collection, cut,
preview, and credit files are uploaded to the intermediate bucket. With an S3
output collection, `sreview-transcode` uploads each output file to the output
bucket.

### 8. Serve review media and publish output

The intermediate collection is what the review page displays. If it is in S3,
configure a bucket policy, CDN, or reverse proxy so that the file names resolve
under `vid_prefix`:

```perl
$vid_prefix = 'https://media.example.org/video';
```

Do not add a trailing slash. SReview does not copy or proxy intermediate files
to that URL. When `vid_prefix` contains a host, SReview adds that host to the
review page's media Content-Security-Policy; `finalhosts` does the same for
final review. See
[Paths and storage configuration](../reference/configuration/paths-and-storage.md#serving-review-media).

The output collection is separate. Its bucket is not a public URL by itself.
Advertise the published URLs with `output_video_url_format`, copy files to
their destination with upload actions, or put a CDN in front of the output
bucket. For the available settings, see
[`sreview-upload`](../reference/cli/sreview-upload.md) and
[Publishing and serving](../reference/deployment/storage-layouts.md#publishing-and-serving).

## Verify

Check that detection sees the input objects:

```bash
sudo -u sreview sreview-detect --verbose
```

For output, run a transcode and confirm that it exits successfully:

```bash
sudo -u sreview sreview-transcode 1
```

The talk's progress changes to `done`. List the configured bucket with your
provider's console or CLI. The output object should keep the relative path
built from `output_subdirs` and the slug. With the default
`output_subdirs = ['event', 'room', 'date']`, the tested object was:

```text
testevent/main/2026-06-01/quickstart-talk.webm
```

For the intermediate collection, list the bucket and confirm that cut and
preview files were written under the talk's nonce-based path. Then open a
review page and confirm that the preview loads through `vid_prefix`. Serving
the bucket over HTTP was not exercised in this recipe; verify that mapping in
your own environment.

## Roll back

Stop the services that write to the collections, restore the previous
collection settings, and copy any required objects back to local storage
before switching the access method back:

```bash
sudo systemctl stop sreview-web sreview-dispatch
sudo cp /etc/sreview/config.pm.before-s3 /etc/sreview/config.pm
sudo systemctl start sreview-web sreview-dispatch
```

Do not delete bucket data until it has been copied or backed up. Objects that
were already published remain in the bucket; remove them through your normal
retention process.

## Notes

- Collection object keys are relative names. For input, the key must match
  `parse_re`. For output, the key is built from `output_subdirs` and the talk
  slug. For intermediate files, the key uses the talk's nonce-based
  `relative_name`. Do not prefix keys with the bucket name.
- Media commands download S3 objects into `workdir` before processing them.
  This includes `sreview-cut` reading an input recording and `sreview-upload`
  reading an output file. Include those downloads in the `workdir` sizing; see
  [Storage sizing](../reference/deployment/storage-sizing.md#workdir).
- Multipass logs are not stored as collection objects when the output uses S3
  or SFTP. They stay on the host running the transcode.
- Listing a large bucket can be slow and expensive. Keep the input and
  intermediate buckets scoped and review lifecycle rules before enabling them.
- Every host that touches a collection needs its own credentials for the
  collections it uses through S3. A host that only runs the web interface needs
  read access to the intermediate collection; encoder hosts need read access
  to input and write access to intermediate and output.
- `sreview-upload` reads output objects through the collection API. With S3 it
  downloads the object into `workdir` before running `upload_actions`, so an
  upload action sees a local path. That path ends in the object's full
  relative name. Use the `$base/./$relative_file` form shown in
  [`sreview-upload`](../reference/cli/sreview-upload.md#examples) so
  `rsync -R` starts the preserved path after the temporary directory.
- Tested on Debian 13 with SReview 0.12.0-1, Media::Convert 1.6.1-2~1, and
  SeaweedFS 4.57.

## Related

- [Storage layouts](../reference/deployment/storage-layouts.md)
- [Paths and storage configuration](../reference/configuration/paths-and-storage.md)
- [Files and collections](../reference/files/index.md)
- [Storage sizing](../reference/deployment/storage-sizing.md)
- [Configure shared NFS storage](nfs-storage.md)
- [`sreview-detect`](../reference/cli/sreview-detect.md)
- [`sreview-transcode`](../reference/cli/sreview-transcode.md)
- [`sreview-upload`](../reference/cli/sreview-upload.md)
- [Tutorial chapter 8: Transcoding and publishing](../tutorial/08-transcoding-publishing.md)
