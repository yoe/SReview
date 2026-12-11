# Configure shared NFS storage

**Goal:** put SReview's input, intermediate, and output collections on one NFS
export so every host sees the same relative names.

**Audience:** System administrators.

## When to use this

Use this when the web interface, dispatcher, or encoder workers run on more
than one host. A local disk on each host gives each host a different set of
files; NFS gives them one shared collection.

For a single host, keep the collections on local disk. For object storage or
remote read-only access, see
[Configure S3-compatible object storage](s3-storage.md),
[Storage layouts](../reference/deployment/storage-layouts.md), and
[Paths and storage configuration](../reference/configuration/paths-and-storage.md).

## Prerequisites

- Two or more Debian hosts with fixed IP addresses and working name
  resolution.
- Root or sudo access on the NFS server and every client.
- The same `sreview` UID and GID on every host. NFS stores numeric ownership,
  not user names. See
  [Set up a Grid Engine DRM](gridengine-drm.md#6-allow-the-sreview-user-to-submit)
  if the hosts currently use different IDs.
- A database reachable from every host.
- Enough space on the NFS server for the intermediate and output collections.

## Steps

### 1. Choose the collection root

This example uses `/srv/sreview` on `sreview-master.example.org`. The master
also exports the directory and uses it locally; `sreview-worker.example.org`
mounts it.

| Path | Collection | Writable by |
|---|---|---|
| `/srv/sreview/incoming` | input | the recording system, read by SReview |
| `/srv/sreview/web/public` | intermediate | `sreview` |
| `/srv/sreview/output` | output | `sreview` |
| `/srv/sreview/script-output` | command output | `sreview` |

The relative names below these roots must be identical on every host. Do not
give different hosts different collection roots unless their access method
maps them to the same logical names.

### 2. Export the collection from the master

On the master:

```bash
sudo apt install -y nfs-kernel-server
sudo mkdir -p /srv/sreview/incoming /srv/sreview/web/public \
  /srv/sreview/output /srv/sreview/script-output
sudo chown -R sreview:sreview /srv/sreview/incoming \
  /srv/sreview/web/public /srv/sreview/output /srv/sreview/script-output
```

Restrict the export to the cluster network:

```bash
echo '/srv/sreview 10.0.0.0/24(rw,sync,no_subtree_check)' | \
  sudo tee -a /etc/exports
sudo exportfs -ra
sudo systemctl enable --now nfs-server
sudo exportfs -v
```

The default `root_squash` setting is suitable: remote root is not trusted, but
the `sreview` user keeps its numeric UID and can write the collection
directories.

### 3. Mount the export on each client

On every worker:

```bash
sudo apt install -y nfs-common
sudo mkdir -p /srv/sreview
echo 'sreview-master.example.org:/srv/sreview /srv/sreview nfs defaults 0 0' | \
  sudo tee -a /etc/fstab
sudo mount -a
findmnt -T /srv/sreview
```

Use `nfs` rather than a version-specific filesystem type; the kernel
negotiates the highest NFS version supported by the server. Use the NFS
server's FQDN, not a name that resolves differently on different hosts.

### 4. Check UID/GID and permissions

Run this on the master and on every client:

```bash
id -u sreview
id -g sreview
```

The numbers must match. If they differ, fix the account before writing data;
NFS will otherwise show the files as owned by a different numeric ID. Changing
the UID after files exist also requires updating their ownership.

Check that the `sreview` user can write the shared collections from a client:

```bash
sudo -u sreview touch /srv/sreview/output/nfs-test
ls -ln /srv/sreview/output/nfs-test
```

On the master, the file should have the `sreview` UID and GID. Remove the test
file when done.

### 5. Configure SReview

On every host, set the same collection paths and use `direct` access:

```perl
$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
$script_output = '/srv/sreview/script-output';
$workdir = '/var/tmp';

$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
};
```

`workdir` is local scratch space; keep it on fast local disk and do not put it
on NFS. `script_output` is written by the commands the dispatcher runs. If
those commands run on another host, either share `script_output` through NFS
or point the scheduler's stdout/stderr options at a shared path.

The web server needs read access to `pubdir`. The `sreview` user needs write
access to the intermediate and output collections.

For sizing `workdir`, `pubdir`, and `outputdir`, see
[Storage sizing](../reference/deployment/storage-sizing.md).

## Verify

On a client, confirm the mount and shared write:

```bash
findmnt -T /srv/sreview
sudo -u sreview touch /srv/sreview/output/nfs-test
ls -ln /srv/sreview/output/nfs-test
```

On the master, the same file should be visible with the `sreview` UID/GID.

Run SReview's read paths from a client:

```bash
sudo -u sreview sreview-detect --verbose
sudo -u sreview sreview-import
```

`sreview-detect` should find the input collection and `sreview-import` should
read the schedule source without errors. The commands must not fall back to a
local directory with the same name.

Restart the services that use the collections:

```bash
sudo systemctl restart sreview-web
```

If the host runs a dispatcher, restart `sreview-dispatch` as well.

## Roll back

Stop the services that write to the collections, then unmount on each client:

```bash
sudo systemctl stop sreview-web sreview-dispatch cron
sudo umount /srv/sreview
```

Remove the `/srv/sreview` line from `/etc/fstab` on the client. On the master,
remove the export line from `/etc/exports` and reload:

```bash
sudo exportfs -ra
```

Restore the previous local paths in `/etc/sreview/config.pm` before starting
the services again. Do not delete the NFS data until it has been copied or
backed up.

## Notes

- NFS is shared storage, not a backup. Back up the database and output
  collection independently.
- Keep `workdir` on local disk. Cutting and transcoding create large temporary
  files, and NFS latency makes them slower.
- Restrict the export to the cluster subnet. `root_squash` is the default and
  is appropriate for the `sreview` user. If a firewall is active, allow NFS
  TCP port 2049 between the server and the clients.
- S3, SFTP, and HTTP input access download collection objects into `workdir`
  before processing. Include those downloads in the `workdir` sizing above.
  HTTP uses the process `TMPDIR`, which `sreview-cut` sets to `workdir`.
- `S3`, `SFTP`, `HTTP`, and `HTTP::nginx::JSON` are alternative access methods.
  See [Paths and storage configuration](../reference/configuration/paths-and-storage.md).
  SFTP is alpha quality.
- Tested on Debian 13 with SReview 0.11.1-1 on two VMs sharing an NFS export
  at `/srv/sreview` (the `nfs` mount negotiated NFSv4.2). A client wrote files
  as `sreview`, the master saw the same numeric ownership, and
  `sreview-detect` and `sreview-import` ran successfully from the client. Full
  cutting and transcoding were not run over NFS.

## Related

- [Storage layouts](../reference/deployment/storage-layouts.md)
- [Storage sizing](../reference/deployment/storage-sizing.md)
- [Paths and storage configuration](../reference/configuration/paths-and-storage.md)
- [Set up a Grid Engine DRM](gridengine-drm.md)
- [Configure multiple dispatchers without a DRM](multiple-dispatchers.md)
- [Scaling and multiple hosts](../reference/deployment/scaling.md)
