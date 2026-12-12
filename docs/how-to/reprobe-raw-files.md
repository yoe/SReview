# Force a raw-file reprobe

**Goal:** make `sreview-detect` probe an existing raw file again and update
the stored duration information.

**Audience:** system administrators.

## When to use this

Use this after changing duration-probing settings, after replacing a
recording in place, or when a raw file's stored duration is wrong but the file
is already known to SReview. Detection normally skips an unchanged file, so you must
make it look changed before it will probe it again.

## Prerequisites

- The raw file exists at its configured relative name and is readable by the
  `sreview` user for probing.
- A `raw_files` row for that file.
- Permission to update the database and run `sreview-detect`.
- The duration-probing settings you want the reprobe to use are configured.

You do not need write access to the collection itself. The reprobe is forced
by changing the stored `mtime` in the database, so the same procedure works
for direct, NFS, S3, and SFTP collections.

## Steps

### 1. Record the current row

```bash
sudo -u postgres psql -d sreview -c \
  "select id, filename, starttime, endtime, mtime
   from raw_files
   where filename = 'main/2026-06-01/13:00:00.mp4';"
```

Note the `mtime` and `endtime`. The reprobe should update `mtime` and may
update `endtime`.

### 2. Set the stored modification time to an old value

Update the stored modification time in the database:

```bash
sudo -u postgres psql -d sreview -c \
  "update raw_files set mtime = 0
   where filename = 'main/2026-06-01/13:00:00.mp4';"
```

Detection compares the stored `mtime` with the collection's modification
time. Setting the stored value to a clearly old value makes the next run see a
difference and re-probe the file.

This works the same way for direct, NFS, S3, and SFTP collections; no
collection-specific metadata API is needed.

### 3. Run detection

```bash
sudo -u sreview sreview-detect --verbose
```

A changed existing file produces a line like:

```text
found .../13:00:00.mp4 ...passes regex ... is known ... but has changed ... length stored
```

### 4. Verify the result

```bash
sudo -u postgres psql -d sreview -c \
  "select id, filename, starttime, endtime, mtime
   from raw_files
   where filename = 'main/2026-06-01/13:00:00.mp4';"
```

The `mtime` should be the new value, and the row count must stay at one:

```bash
sudo -u postgres psql -d sreview -c \
  "select count(*) from raw_files
   where filename = 'main/2026-06-01/13:00:00.mp4';"
```

If the duration changed, `endtime` should change while `starttime`, room, and
stream stay the same. Detection updates the duration and modification time; it
does not re-derive the start time or the talk association.

## Roll back

There is no separate rollback for a reprobe. If the new duration is wrong,
correct the relevant duration-probing setting and force another reprobe by
setting the stored `mtime` to an old value again. If the original stored
values must be restored exactly, restore the database backup rather than
editing `raw_files` by hand.

## Notes

- Detection only re-probes a known file when its stored modification time
  differs from the collection. Running it repeatedly without changing either
  value does nothing.
- Setting the stored `mtime` to an old value is a reliable way to force the
  difference; it is not a special SReview value.
- Do not delete the `raw_files` row just to force a reprobe; that loses its ID
  and can break references and associations.
- Changing duration-probing settings does not update existing rows by
  itself; reprobe after changing them.
- After reprobing, re-cut the affected talk if its stored duration changed.
- Tested by setting a known `raw_files.mtime` to `0` and running
  `sreview-detect`; the log reported `is known ... but has changed ... length
  stored`, the stored `mtime` was restored by the probe, and the row count
  stayed at one.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Configure filename detection](filename-detection.md)
- [Detection and filename conventions](../reference/detection/index.md)
- [`sreview-detect`](../reference/cli/sreview-detect.md)
- [Inspect and repair a stuck job](repair-stuck-job.md)
