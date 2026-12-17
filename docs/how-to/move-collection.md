# Move a collection

**Goal:** move an input, intermediate, output, or extra collection to a new
base location without changing its relative names.

**Audience:** system administrators.

## When to use this

Use this when a collection moves to a new disk, a larger volume, a new NFS
export, or S3-compatible object storage. The database can stay where it is;
what changes is where SReview reads or writes that collection.

For collection terminology and access methods, see
[Storage layouts](../reference/deployment/storage-layouts.md) and
[Files and collections](../reference/files/index.md).

## Prerequisites

- Enough space at the destination for the existing collection.
- A consistent `sreview` user and the required read or write permissions.
- A backup of the collection and the configuration.
- Permission to stop the services or commands that write to the collection.
- Any URL, upload-action, or scheduler configuration that refers to the old
  location.

## Steps

### 1. Identify the collection and its configuration

| Collection | Configuration | Typical writer |
|---|---|---|
| input | `inputglob` | Recording system; SReview only reads it |
| intermediate | `pubdir` | `sreview-cut`, `sreview-previews`, transcode, upload |
| output | `outputdir` | `sreview-transcode`, `sreview-notranscode`, upload |
| extra collection | `extra_collections` and `accessmethods` | `sreview-copy`, injection, publishing actions |

Also check the collection's entry in `accessmethods` and whether it is a
local path, NFS mount, bucket, or remote URL.

### 2. Stop writers and readers

For the intermediate or output collection, back up the configuration and stop
the dispatcher and any manual media commands:

```bash
sudo cp /etc/sreview/config.pm /etc/sreview/config.pm.before-collection-move
sudo systemctl stop sreview-dispatch
```

For the intermediate collection, also stop the web interface if it serves
previews from that collection:

```bash
sudo systemctl stop sreview-web
```

For the input collection, coordinate with the recording system. Do not move
files while the recorder is still writing them.

For an extra collection, stop the upload, sync, or publish actions that use
it.

### 3. Copy within the same storage type

If the collection stays on the same kind of backend, such as `direct` to
`direct`, use `rsync` to preserve the directory structure and ownership:

```bash
old=/srv/sreview/output
new=/srv/sreview/output-new
sudo mkdir -p "$new"
sudo chown sreview:sreview "$new"
sudo rsync -a "$old"/ "$new"/
```

Keep the same relative names below the new root. The database stores those
names, not the absolute path. For a bucket or remote collection, use the
provider's copy or sync tool instead of `rsync`.

### 4. Copy between storage types

When the backend changes, for example `direct` to `S3` or `S3` to `direct`,
do not copy files with a filesystem tool. Use `sreview-copy` with a temporary
extra collection so SReview handles the download and upload.

Keep the current collection as its existing type, and add the destination as
a temporary extra collection. For a direct-to-S3 output move, the relevant
configuration is:

```perl
$extra_collections = {
    'output-new' => 'sreview-output',
};

$accessmethods = {
    input        => 'direct',
    intermediate => 'direct',
    output       => 'direct',
    'output-new' => 'S3',
};
```

Keep any existing entries for other collections; only add the temporary
collection and change the one being moved. If the destination is S3, configure
its credentials in `s3_access_config` as described in
[Configure S3-compatible object storage](s3-storage.md).

Then copy each relative name from `output` to `output-new`:

```bash
cd /srv/sreview/output
find . -type f -printf '%P\n' | while IFS= read -r rel; do
    sudo -u sreview sreview-copy -i output -o output-new -f "$rel"
done
```

`sreview-copy` has no recursive mode; it copies one relative file at a time.
For an S3, SFTP, or HTTP source, list the source keys with the provider's CLI
or a small listing script and pass the relative names to the loop instead of
using `find`.

After the copy has been verified, switch the primary collection to the new
backend:

```perl
$outputdir = 'sreview-output';
$accessmethods->{output} = 'S3';
```

Then remove the temporary extra collection entries. The files are already in
the bucket under the same relative names, so no second copy is needed.

The same pattern applies to other collections:

- input: copy `input` to a temporary extra collection, then set `inputglob`
  to the new base or bucket and update `accessmethods->{input}`;
- intermediate: copy `pub` (the intermediate alias) to the temporary
  collection, then update `pubdir` and `accessmethods->{intermediate}`;
- extra collection: copy from the old extra name to the temporary name, then
  rename its configuration entries.

`--move` deletes the source after `store_file` returns. It is useful when
destination storage is tight, because it avoids keeping two full copies. It
does not verify the copied contents, though: `sreview-copy` does not compare
the source and destination before deleting.

!!! bug "`--move` can delete the source after a failed copy"

    A destination write failure can leave the source deleted and the
    destination missing. `sreview-copy` should check the copy result and the
    destination before deleting the source. Until then, copy first, verify the
    destination, and delete the source separately.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/56)

When in doubt, copy first and delete the source manually after verification.

### 5. Update the collection configuration

Use the setting for the collection you moved.

Input collection:

```perl
$inputglob = '/srv/sreview/incoming-new/*/*/*';
```

For S3 input, set `inputglob` to the bucket name instead. The relative names
below the collection root must stay the same.

Intermediate collection:

```perl
$pubdir = '/srv/sreview/web/public-new';
```

Output collection:

```perl
$outputdir = '/srv/sreview/output-new';
```

Extra collection:

```perl
$extra_collections->{publish} = '/srv/sreview/publish-new';
```

Update `accessmethods` when the backend changes, for example from `direct` to
`S3`:

```perl
$accessmethods->{output} = 'S3';
```

The configured value is a base path, URL, or bucket name, not a full file
path.

### 6. Update URLs and publishing paths if needed

If the collection is served over HTTP or copied by an upload action, update
the settings that depend on the old location:

- intermediate: `vid_prefix`, and any proxy or CDN mapping;
- output: `eventurl_format`, `output_video_url_format`, upload actions, and
  `published_headers`;
- extra collections: the actions that copy or publish from them.

If the public URL stays the same and only the storage behind it changes, these
may not need changes.

### 7. Start the services

```bash
sudo systemctl start sreview-web sreview-dispatch
```

Start only the services that were running before the move.

## Verify

Verify the collection you moved:

- **input:** run `sreview-detect --verbose`; it should find the existing files
  under the new root without creating duplicate raw-file records.
- **intermediate:** run `sreview-previews` on a test talk and confirm that the
  preview is written below the new `pubdir`; open a review page and confirm
  that the video and audio samples load.
- **output:** run `sreview-transcode` or `sreview-notranscode` on a test talk
  and confirm that the new file appears below the new `outputdir`; check
  `/released`.
- **extra collection:** run the copy, injection, or publishing action that
  uses it and confirm that the destination contains the expected relative
  path.

In every case, confirm that no new files are being written below the old
root.

## Roll back

Stop the services, restore the previous configuration, and start them again:

```bash
sudo systemctl stop sreview-web sreview-dispatch
sudo cp /etc/sreview/config.pm.before-collection-move /etc/sreview/config.pm
sudo systemctl start sreview-web sreview-dispatch
```

Keep the old collection until the new location has been verified. Do not
delete it immediately after the copy.

## Notes

- Relative names must not change. The database, review pages, and `/released`
  use them to locate files.
- The configured value is a collection root or bucket name. Do not include
  event, room, date, or slug components there; those come from
  `output_subdirs` for output files.
- The input collection is the only irreproducible data. Confirm its backup
  before moving it.
- The intermediate collection can usually be regenerated by re-cutting; it is
  still the fastest source of existing previews and review media.
- `sreview-copy` copies one file at a time and downloads the source into
  `workdir` before uploading it. Include that temporary space in the sizing
  for a cross-type move.
- `sreview-copy --move` deletes the source after the destination store and
  saves temporary space, but it does not verify that the copied contents
  match. A failed destination write can remove the source with no destination
  file. Verify first, or copy and delete separately.
- A deliberate write-failure test removed the source and produced no
  destination file.
- With `direct` access, multipass logs sit beside the output files. Copy them
  with the collection. With S3 or SFTP, they are not collection objects.
- Moving one collection does not move the database or the other collections.
- If the published URL changes, update URL-building settings and upload
  actions, not just the collection root.
- The test copied the output collection with `rsync`, pointed `outputdir` at
  the new root, and published an output with `sreview-notranscode`; the new
  file appeared under the new root.
- The test also moved the input root and ran `sreview-detect`, and moved the
  intermediate root and ran `sreview-previews`; both used the new roots.
- A cross-type test copied a file from direct output to a temporary S3
  collection with `sreview-copy`.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Storage layouts](../reference/deployment/storage-layouts.md)
- [Files and collections](../reference/files/index.md)
- [Configure shared NFS storage](nfs-storage.md)
- [Configure S3-compatible object storage](s3-storage.md)
- [Back up and restore SReview data](backup.md)
- [`sreview-detect`](../reference/cli/sreview-detect.md)
- [`sreview-previews`](../reference/cli/sreview-previews.md)
- [`sreview-notranscode`](../reference/cli/sreview-notranscode.md)
- [Publishing and serving](../reference/deployment/storage-layouts.md#publishing-and-serving)
