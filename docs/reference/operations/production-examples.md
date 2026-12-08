# Production configuration examples

**Audience:** administrators planning a real event who want a starting point
rather than a lab configuration.

These are starting points, not complete production configurations. Validate
every value with `sreview-config --action=dump`, and test the pipeline with a
disposable talk before the event.

## Small event

A single host runs the database, web interface, dispatcher, encoder, and
detection. Storage is local.

| Area | Choice |
|---|---|
| Database | PostgreSQL on the same host. |
| Collections | `direct`, local filesystem. |
| Scheduler | None; one dispatcher per worker core, `query_limit = 1`. |
| Review | `preview` and `finalreview`. |
| Media serving | `sreview-web` serves `pubdir` at the site root, `vid_prefix = ''`. |
| Notifications | Optional; skip with `sreview-skip` if not needed. |
| Backup | Database dump plus output collection. |

Key configuration:

```perl
$dbistring = 'dbi:Pg:dbname=sreview';
$event = 'myconf';

$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
$workdir = '/var/tmp';

$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
};

$output_profiles = ['webm'];
$output_subdirs = ['event', 'room', 'date'];

$template_format = 'svg';
$preroll_template = '/etc/sreview/preroll.svg';
$postroll_template = '/etc/sreview/postroll.svg';

$query_limit = 1;

# Cleanup runs only when sreview-upload runs. With uploading set to
# sreview-skip, leave this at none or previews will not be removed.
$cleanup = 'none';
```

Use the default `state_actions` for cutting, previews, and transcoding.
Configure `notification`, `uploading`, `publishing`, and `finalreview` as
`sreview-skip` unless you add those stages.

Run one dispatcher per CPU core on the host.

## Medium event

Several rooms and encoder workers. The database and web interface stay on a
small host; media lives on shared NFS; a scheduler distributes jobs.

| Area | Choice |
|---|---|
| Database | Dedicated host or the web host. |
| Collections | `direct` over NFS, mounted at the same paths on every worker. |
| Scheduler | Grid Engine or equivalent; one dispatcher, `query_limit = 0`. |
| Review | `preview`, notifications, and `finalreview`. |
| Media serving | Dedicated web server or reverse-proxy alias for `/video`. |
| Notifications | Email on preview and final review. |
| Backup | Database, output, configuration, templates. |

Key configuration:

```perl
$dbistring = 'dbi:Pg:dbname=sreview;host=db.example.org';
$event = 'myconf';

$inputglob = '/srv/sreview/incoming/*/*/*';
$pubdir = '/srv/sreview/web/public';
$outputdir = '/srv/sreview/output';
$workdir = '/var/tmp';

$accessmethods = {
    input => 'direct',
    intermediate => 'direct',
    output => 'direct',
};

$output_profiles = ['webm', 'mp4'];
$output_subdirs = ['event', 'room', 'date'];

$vid_prefix = '/video';
$query_limit = 0;
$cleanup = 'none';
```

Use the `qsub` state actions from [Grid Engine](../deployment/gridengine.md).
For notifications:

```perl
$urlbase = 'https://review.example.org';
$email_from = 'SReview <sreview@example.org>';
$notify_actions = ['email'];
$notify_email_template = '/etc/sreview/notify-email.txt';
$notify_email_subject = 'Review requested: <%== $title %>';
```

Add `notification => 'sreview-notify <%== $talkid %>'` to the existing
`state_actions` map. Enable final review with `output_video_url_format` and a
`notify_final` state entry.

Keep `pubdir` on shared storage or serve it from a dedicated media host.
Workers need local `workdir` space.

## Large event

Multiple web instances, object storage, and a scheduler or Kubernetes
dispatch. Media is served from object storage or a CDN.

| Area | Choice |
|---|---|
| Database | Dedicated PostgreSQL with raised `max_connections`. |
| Collections | `S3` for input/intermediate/output, or direct over a fast shared filesystem. |
| Scheduler | Grid Engine, another DRM, or Kubernetes dispatch. |
| Web | Multiple `sreview-web` instances behind a TLS proxy. |
| Media serving | Object-store/CDN URL in `vid_prefix`. |
| Notifications | Email and/or command actions. |
| Backup | Database, output, configuration, secrets. |

Key configuration:

```perl
$dbistring = 'dbi:Pg:dbname=sreview;host=db.example.org';
$event = 'myconf';

$accessmethods = {
    input => 'S3',
    intermediate => 'S3',
    output => 'S3',
};

$inputglob = 'videos-input';
$pubdir = 'videos-intermediate';
$outputdir = 'videos-output';

$s3_access_config = {
    default => {
        aws_access_key_id => '...',
        aws_secret_access_key => '...',
    },
};

$output_profiles = ['webm', 'mp4'];
$output_subdirs = ['event', 'room', 'date'];

$vid_prefix = 'https://media.example.org/review';
$finalhosts = 'media.example.org';
$urlbase = 'https://review.example.org';

$query_limit = 0;
$cleanup = 'none';
```

Remember that with S3:

- `inputglob` is the bucket name, not a filesystem glob;
- multipass logs are not stored as objects;
- `vid_prefix` must point at a public bucket or CDN endpoint;
- workers still need local `workdir` space.

For final-review players:

```perl
$output_video_url_format =
    'https://media.example.org/videos/<%== $year %>/<%== $talk->slug %>.<%== $exten %>';
$eventurl_format =
    'https://event.example.org/talks/<%== $talk->slug %>';
```

Run web instances with the same `secret`, database, event, templates, and
collection configuration. Put them behind the proxy described in
[reverse proxy](../deployment/reverse-proxy.md).

## Decisions that apply to every size

| Decision | Guidance |
|---|---|
| Scheduler | Use one for more than a handful of talks, especially to prioritise cutting over transcoding. |
| Input backup | Verify it independently; it is the only irreproducible data. |
| Output publishing | Use upload actions or a separate object-store/CDN endpoint. |
| Cleanup | Keep intermediate files until review and final publishing are stable. |
| Notifications | Set `urlbase` before enabling email. |
| Final review | Configure `output_video_url_format` or the page has no players. |
| Templates | Keep credit, metadata, and email templates identical on every host that renders them. |
| Monitoring | Watch `progress = 'done'` stuck talks; that usually means no dispatcher. |

## Before the event

- run a disposable talk through detection, cutting, preview, review,
  transcode, upload, and final review;
- restore a database and media backup at least once;
- verify review, final-review, and injection links over the public URL;
- verify credit, metadata, and email templates;
- check free space on every collection and `workdir`;
- confirm the dispatcher and scheduler capacity.

## See also

- [Scaling and multiple hosts](../deployment/scaling.md)
- [Storage layouts](../deployment/storage-layouts.md)
- [Grid Engine](../deployment/gridengine.md)
- [Kubernetes and OpenShift](../deployment/kubernetes.md)
- [Reverse proxy](../deployment/reverse-proxy.md)
- [Configuration options](../configuration/all-options.md)
- [Backup and restore](backup-restore.md)
- [Monitoring and health checks](monitoring.md)
