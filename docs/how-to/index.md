# How-to guides

**Audience:** varies by recipe. Each guide states whether it is intended for
system administrators, event organisers, reviewers, or developers.

This section is the task-oriented part of the documentation. Each page solves
one operational goal, such as installing SReview, configuring notifications,
using S3 storage, recovering a broken talk, or integrating with the API.

## Available recipes

| Recipe | Audience |
|---|---|
| [Install SReview on a single host](install-single-host.md) | System administrators |
| [Put SReview behind a TLS reverse proxy](tls-reverse-proxy.md) | System administrators |
| [Configure systemd services and cron](systemd-cron.md) | System administrators |
| [Configure multiple dispatchers without a DRM](multiple-dispatchers.md) | System administrators |
| [Set up a Grid Engine DRM](gridengine-drm.md) | System administrators |
| [Configure shared NFS storage](nfs-storage.md) | System administrators |
| [Configure S3-compatible object storage](s3-storage.md) | System administrators |
| [Import a schedule](import-schedule.md) | System administrators and event organisers |
| [Configure filename detection](filename-detection.md) | System administrators |
| [Force a raw-file reprobe](reprobe-raw-files.md) | System administrators |
| [Fix timezone or start-time mismatches](timezone-mismatch.md) | System administrators |
| [Enable anonymous reviews](anonymous-reviews.md) | System administrators |
| [Set up volunteer reviewers](volunteer-reviewers.md) | Event organisers and administrators |
| [Configure notifications](notifications.md) | System administrators |
| [Manage talk review states](manage-review-states.md) | System administrators and event organisers |
| [Unpublish a video after final review](unpublish-video.md) | System administrators and event organisers |
| [Add an apology slide](apology-slide.md) | System administrators |
| [Configure opening and closing credits](opening-closing-credits.md) | System administrators |
| [Publish cut or injected files directly](publish-directly.md) | System administrators and event organisers |
| [Inject an existing prerecording](inject-prerecording.md) | System administrators and event organisers |
| [Enable transcription and subtitles](transcription-subtitles.md) | System administrators |
| [Use a custom output profile](custom-output-profile.md) | System administrators |
| [Change audio normalization](audio-normalization.md) | System administrators |
| [Handle stereo versus separate audio streams](audio-streams.md) | System administrators |
| [Apply a custom cut fixup](cut-fixups.md) | System administrators |
| [Back up and restore SReview data](backup.md) | System administrators |
| [Recover from a failed transcode](recover-failed-transcode.md) | System administrators |
| [Inspect and repair a stuck job](repair-stuck-job.md) | System administrators |
| [Rotate secrets and API keys](rotate-secrets.md) | System administrators |
| [Change an administrator password](change-admin-password.md) | System administrators |
| [Move a collection](move-collection.md) | System administrators |
| [Change the active event](change-active-event.md) | System administrators and event organisers |

More recipes will be added as the reference manual matures. Until then, see
the [installation](../installation.md) and [production](../production.md)
pages.
