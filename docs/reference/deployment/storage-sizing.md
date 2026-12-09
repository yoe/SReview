# Storage sizing

**Audience:** administrators planning disk space for SReview's collections.

The estimates below are derived from the code and the shipped output profiles.
They are starting points, not measurements of your media. Measure one real
talk and adjust.

The collections themselves are described in
[Storage layouts](storage-layouts.md) and
[Paths and storage configuration](../configuration/paths-and-storage.md).
For an NFS example, see
[Configure shared NFS storage](../../how-to/nfs-storage.md).

## Workdir

`workdir` is per-host scratch space. Each concurrent `sreview-cut` creates its
own temporary directory there and removes it when the command finishes. One
cut writes:

- the cut fragments for `pre`, `main`, and `post`;
- concatenated copies of those fragments;
- temporary segment and concatenation files around the cut point;
- temporary copies for audio normalization and A/V sync.

Let `C` be the compressed size of the cut material: the talk duration plus up
to 20 minutes before and 20 minutes after. Let `R` be the compressed size of
the raw recording or recordings that `sreview-cut` reads. Peak use is roughly:

```text
direct input:  3–4 × C
remote input:  3–4 × C + R
```

The extra `R` for S3, SFTP, and HTTP input is the downloaded source. Multiply
the result by the maximum number of cuts that can run concurrently on the host
and add 20–30% headroom.

Examples, assuming the full 20 minutes before and after exist:

- A 30-minute talk at 5 Mbit/s has `C` ≈ 2.6 GB (70 minutes of cut material).
  Allow roughly 8–10 GB per `direct` cut. With a one-hour remote raw file
  (`R` ≈ 2.3 GB), allow roughly 10–13 GB per cut.
- A 60-minute talk at 10 Mbit/s has `C` ≈ 7.5 GB (100 minutes of cut
  material). Allow roughly 22–30 GB per `direct` cut. With a two-hour remote
  raw file (`R` ≈ 9 GB), allow roughly 31–39 GB per cut.

Four concurrent cuts need roughly four times those values, plus the headroom
above. Measure one real cut with `du` while it runs and adjust. Keep `workdir`
on local disk; do not put it on a shared export.

S3, SFTP, and HTTP input access download collection objects into `workdir`
before processing. HTTP uses the process `TMPDIR`, which `sreview-cut` sets to
`workdir`. The extra `R` above covers that download.

## Intermediate collection (`pubdir`)

`sreview-cut` writes, per talk:

- the `pre.mkv`, `main.mkv`, and `post.mkv` cut files, totaling `C`;
- credit images `pre.png`, `post.png`, and `sorry.png`;
- three 60-second audio samples, each as `.wav`, `.mp3`, and `.ogg`.

`sreview-previews` then writes a preview for each of `pre`, `main`, and
`post`. If the cut codec is already HTML5-compatible and
`force_preview_transcode` is not set, it remuxes the file and the preview is
roughly the same size as the cut. Otherwise it transcodes to `vp8_lq`, which
is much smaller because the video is scaled to one quarter of the original
height and width.

A rough per-talk estimate is:

```text
pubdir per talk ≈ C + P + 40 MB
```

- `C` is the cut material size from the workdir section.
- `P` is the preview size: roughly `C` for remuxed previews, much less for
  `vp8_lq`.
- The audio samples and credit images add about 40 MB.

Multiply by the number of talks whose intermediate files are retained. For
example, 100 one-hour talks at 10 Mbit/s with remuxed previews need roughly
1.5 TB, because `C` is about 7.5 GB and `P` is about the same. With `vp8_lq`
previews the requirement is much smaller; measure one talk.

`sreview-cut` deletes the talk's existing intermediate directory before it
starts, so re-cutting a talk replaces its files rather than accumulating new
ones.

## Output collection (`outputdir`)

`sreview-transcode` writes one file per entry in `output_profiles`. The
default is `webm`, which uses the VP9 bitrate table for the output resolution
and frame rate. The duration is the talk plus the preroll and postroll (and
the apology slide if present). The audio bitrate is 128 kbit/s.

The default `webm` profile produces approximately:

| Resolution | Frame rate | Video bitrate | One hour |
|---|---|---:|---:|
| 1080p | up to 30 fps | 1800 kbit/s | 0.87 GB |
| 1080p | above 30 fps | 3000 kbit/s | 1.4 GB |
| 720p | up to 30 fps | 1024 kbit/s | 0.52 GB |
| 480p | up to 30 fps | 750 kbit/s | 0.40 GB |

Add each additional output profile. A `copy` profile is about the size of
`C`; other profiles vary, so measure them. Multipass logs add a small amount
per output file with `direct` access.

## Effect of `cleanup`

The default `cleanup` is `none`, which keeps both intermediate and output
files. The other values change the retention:

| `cleanup` | Intermediate (`pubdir`) | Output (`outputdir`) |
|---|---|---|
| `none` | kept | kept |
| `previews` | removed after upload | kept |
| `output` | kept | removed after actions |
| `all` | removed after upload | removed after actions |

Intermediate cleanup applies in `upload` mode and removes the cut files,
previews, credit images, and audio samples. Output cleanup applies in every
mode and also removes the multipass log entry. Cleanup only runs when the
relevant action list is not empty; with the default `echo` upload action it
would remove output without publishing it.

With `cleanup=output` or `all`, the output collection only needs room for jobs
currently in flight, but the upload or sync actions must copy the files
elsewhere first. With `cleanup=none` or `previews`, size the output collection
for every talk and every output profile.

## Measuring

Use `du -sh` on a real talk while it is being cut, and on the resulting
`pubdir` and `outputdir` trees. Record:

- the raw recording size and bitrate;
- the cut material size;
- the preview size (remux or `vp8_lq`);
- each output profile's size;
- the peak `workdir` use during concurrent cuts.

Then apply the same multipliers to the expected number of talks and
concurrent jobs.

## See also

- [Storage layouts](storage-layouts.md)
- [Paths and storage configuration](../configuration/paths-and-storage.md)
- [Configure shared NFS storage](../../how-to/nfs-storage.md)
- [Scaling and multiple hosts](scaling.md)
- [Media processing](../media-processing/index.md)
