# 11. Adapting to a real event

**Goal:** choose a deployment shape for a real conference, select storage
and notification options, and know which documentation to use next.

The tutorial lab is deliberately small: one synthetic talk, one room, one
worker, development credentials, and no TLS. A real event adds concurrent
rooms, many talks, reviewers, publishing deadlines, and failure modes. This
chapter is a design guide rather than another command sequence. It maps the
pieces you have used to three deployment shapes and gives you a worksheet
for planning.

## 1. Start with the event, not the software

Before choosing a deployment, write down:

- how many rooms record at the same time;
- how many recorded hours per day and how many talks;
- who reviews talks, and how quickly;
- when and where the videos must be published;
- where the raw files arrive and how large they are;
- how much transcoding capacity and time you have;
- what happens if a recording, worker, disk, or database fails;
- who administers the system and how secrets are handled.

Two numbers drive most choices:

- **Transcode capacity.** Measure one talk on your hardware. A conference
  with many recorded hours can need more CPU time than the event itself
  lasts. The dispatcher can prioritize short cutting and preview jobs over
  long transcodes.
- **Review capacity.** A one-hour talk does not take an hour to review, but
  reviewers still need time per talk. Divide the total review time by the
  number of reviewers to see whether your deadline is realistic.

Recorded hours also determine storage: raw input, intermediate review
files, and final output all coexist during the event. The intermediate
collection can be cleaned up; the input and output are the long-lived
collections.

## 2. Three deployment shapes

| Shape | Typical event | Main components | Main risk |
|---|---|---|---|
| Small | One room, one recording stream, a handful of talks. | One host with web, database, dispatcher, local storage, and cron for detect/import. | A long transcode blocks other work on the single dispatcher. |
| Medium | Several rooms, dozens of talks, a few workers, an existing file server. | Web/database host, shared storage, several encoder hosts, and a Distributed Resource Manager. | Queue and storage configuration become the fragile parts. |
| Large | Many concurrent rooms, many talks and reviewers, strict publishing deadline, cloud or cluster infrastructure. | Web service (replicas optional for reliability), database (replication optional), object storage, many workers, Kubernetes or a scheduler, notifications, backups, monitoring. | Operational complexity and review coordination. |

These are guideposts, not thresholds. A one-room event with a very tight
publishing deadline can need more capacity than a three-room event with
relaxed deadlines. A small event can also use the same components as a
larger one; it does not need the extra hosts yet.

## 3. Small: one room, one host

A small installation can run everything on one machine:

- `sreview-web` and PostgreSQL;
- one `sreview-dispatch` process;
- `sreview-detect` and `sreview-import` from cron;
- input, intermediate, output, configuration, and script output on local
  disks;
- review through the web interface, with the speaker or an administrator
  doing the review;
- publishing by copying the output collection to a web server, or by
  serving a directory that SReview writes directly.

Keep `query_limit` at 1, or run as many dispatchers as you have useful CPU
cores. The risk is that a transcode can occupy the only dispatcher for a long
time. If review turnaround matters more than immediate final output, review
first and transcode after the event, or add a second host for transcoding.

Without a Distributed Resource Manager, you can also run multiple
dispatchers with different `state_actions` using separate configuration
files or environment overrides. Give one dispatcher only the short
review-path states, such as `cutting`, `generating_previews`, and
`notification` (plus `injecting` if you use it), and never give it a
transcode action. Let another dispatcher handle `transcoding` and the later
stages. The dedicated dispatcher stays available to re-cut a talk
while a long transcode is running, so interactive review is less likely to
wait behind transcoding. This is a manual version of the priority split a
Distributed Resource Manager provides.

Back up the database, configuration, input, and output as described in
[chapter 10](10-running-the-system.md). Replace the development `secret`,
API key, and database password. Put the web interface behind TLS, preferably
through a reverse proxy.

## 4. Medium: several rooms, shared storage, a Distributed Resource Manager

Once recordings arrive from more than one room, or one host cannot keep up,
separate the roles:

- a database and web host;
- one or more encoder hosts;
- storage accessible to all of them;
- a Distributed Resource Manager such as gridengine, SLURM, PBS, or Torque
  to place jobs.

A worker cannot cut a recording it cannot see, so every host needs access to
the collections. The access method does not have to be the same on every
host, and a `direct` mount does not have to be at the same path. What must
match is the relative file name inside the collection. For example, the host
running `sreview-detect` can use `HTTP::nginx::JSON` for the input collection
so it can enumerate the directory, while the workers use plain `HTTP` to
fetch the same relative file names. If you do this, each host's collection
configuration will differ.

Use a shared filesystem such as NFS with `direct`, or an object store with
`S3`, when that is the simplest way to give every host access. The
requirement is matching relative names, not identical mounts.

In this shape, `sreview-dispatch` does not run the media commands directly.
It submits them to the Distributed Resource Manager through `state_actions`.
Set `query_limit` to 0 when one dispatcher owns the whole queue. A typical
priority split is:

- high priority for cutting and preview generation, because reviewers are
  waiting;
- lower priority for transcoding, because it is long-running and less
  urgent;
- normal or lower priority for upload and notification after the transcode.

The [installation guide](../how-to/install-single-host.md) has a complete gridengine
example. The important configuration idea is that `state_actions` is the
integration point; the dispatcher does not know which scheduler you use.

## 5. Large: many rooms, notifications, volunteers, object storage

A large event usually combines several of these:

- a reverse proxy for TLS and access control; multiple web replicas are
  optional and usually a reliability choice, not a performance requirement;
- a managed or replicated PostgreSQL database, also usually for reliability
  rather than routine web load;
- object storage for raw input, intermediate files, and output;
- many encoder workers, scheduled by Kubernetes, a Distributed Resource
  Manager, or a custom job queue;
- notifications to speakers and track managers, plus a chat or IRC channel;
- publishing to a CDN or mirrors when the event expects a lot of viewers,
  using the `publishing` state;
- a volunteer review queue and, optionally, final review;
- monitoring for queue depth, stuck talks, failed jobs, disk or bucket
  usage, and backup success.

The web interface is not normally used by a large number of people at once.
A single web service is usually enough. Put it behind a reverse proxy for
TLS, and add replicas or database replication only when you need the
reliability, not because the review interface is expected to be a
high-traffic site.

The repository contains a Helm chart and an OpenShift template for
container-based deployments. The Helm chart can run an internal PostgreSQL
and S3-compatible object store; for a real large event, use external managed
services or carefully operated storage. Treat the OpenShift template as a starting point, not as a
production-tested platform.

### Volunteers and rooms

Volunteers work from `/volunteer/list`. Each load claims up to five
unassigned `preview` talks. The claim query does not filter by the volunteer's
room, so a large multi-room event needs either a coordinated small pool,
manual assignment with SQL, or a code change. Chapter 9 describes the
current behaviour and its limits.

!!! note "Room-limited volunteer claiming"

    Applying the room limit to the claim query would be a possible
    improvement. It is not implemented.

    [This improvement is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/30)

For a large event, also consider final review. It catches broken publishes
and title problems after transcoding, but it adds another human stage and
requires the `notify_final` action, a configured `finalreview` stage, and
`output_video_url_format`.

### Crowdsourced review and transcode capacity

If review is crowdsourced to speakers, transcode demand is very high during
the event and immediately afterwards, as approved talks arrive. It tails off
as reviews finish and as speakers who delayed get around to their talk. A
fixed worker pool sized for the peak sits idle later; a pool sized for the
average misses the peak. Use a container orchestrator or a Distributed
Resource Manager to add and remove workers as the queue changes, and plan the
ramp and the peak capacity.

Crowdsourcing reduces your own team's review burden, but not every speaker
responds. Keep a small volunteer team to finish talks that nobody reviewed;
the volunteer queue and the broken-talks view are the tools for that.

### Do a dry run before the event

Run a full rehearsal with the real storage, the real schedule format, the
real notification recipients, and at least one complete talk through review,
transcode, and publishing in the days before the event, not the night before.
If review or publishing breaks while speakers are trying to review, they may
not come back and try again. A dry run protects the review response rate as
well as the system.

## 6. Storage choices

SReview accesses media through collections. The `accessmethods` configuration
selects an implementation for each collection:

```perl
$accessmethods = {
    input        => 'direct',
    intermediate => 'direct',
    output       => 'S3',
};
```

The values are class names below `SReview::Files::Collection::`. You can mix
methods; the input, intermediate, and output collections do not have to use
the same backend.

| Access method | Good for | Watch out for |
|---|---|---|
| `direct` | Local disks, NFS, or another filesystem reachable from each host. | Every host needs access and permissions; local-only disks do not work across hosts. Mount paths may differ as long as relative file names match. |
| `S3` | Object storage, cloud workers, Kubernetes, and large output collections. | Used in production and extensively tested in CI. Configure `s3_access_config`; listing a bucket and downloading files has latency; lifecycle rules must not delete live data. |
| `SFTP` | An existing file server that already accepts uploads over SSH. | Alpha quality; do not rely on it for production environments. Configure `sftp_access_config`; files are downloaded to temporary storage. |
| `HTTP` | Fetching a known file from a plain HTTP URL. | Read-only; it cannot enumerate a directory or create files. Use `HTTP::nginx::JSON` when the input collection needs discovery. |
| `HTTP::nginx::JSON` | Reading input from an nginx JSON directory index. | Read-only for input discovery; cannot create files, so it is not an output backend. |

The tested tutorial path uses `direct` for all three collections. S3 is
production-used and has CI coverage, but the tutorial itself does not exercise
it. The SFTP implementation is alpha quality and should not be used for a
production event. HTTP is read-only as described above.

The intermediate collection must be served over HTTP(S) to the reviewer's
browser. The web service can serve it from `pubdir` at the site root, with
`vid_prefix` empty, or another web server can serve the same relative paths.
Set `vid_prefix` to the HTTP(S) prefix used by the review page; it is only a
URL prefix, not a proxy. The
[architecture reference](../reference/concepts/architecture.md#serving-the-intermediate-collection)
has the full rules. The output collection can be served directly when it is
already readable at the published URL; otherwise use `upload_actions` to copy
or transfer it. When `direct` writes into a live web root, a file may appear
before it is complete, so use an upload or atomic publish step if that
matters.

For a large event with a lot of interest, publishing to a content delivery
network (CDN) or mirroring the output to several hosts is usually worthwhile.
Use the `publishing` state in that case. `upload_actions` can perform the copy
or mirroring, `eventurl_format` identifies the public URL, and
`published_headers` makes the dispatcher wait until the file is actually
visible. This is strongly recommended: without the `publishing` state,
speakers can receive the `announcing` notification before their talk is
available on the CDN or mirrors.

## 7. Notifications and review workflow

Notifications are state actions. A production deployment usually configures:

- `notification` to run `sreview-notify <talkid>` when a preview is ready;
- `announcing` to run `sreview-notify <talkid> announce` after publishing;
- `notify_final` to run `sreview-notify <talkid> notify_final` if final
  review is enabled.

The default actions for `notification` and `announcing` are `sreview-skip`,
and `notify_final` has no default action. Replace or add them when you want
notifications.

The notification actions are configured separately:

- `notify_actions`, `announce_actions`, and `notify_final_actions` choose
  `email`, `command`, or both;
- `notify_commands`, `announce_commands`, and `notify_final_commands` are
  arrays of command arrays, run without a shell;
- `email_from`, the email templates, and the subject settings configure
  email;
- `urlbase` supplies the public URL used in notifications.

The email action sends to the talk's speakers and copies the track managers.
If there are no speaker addresses but there are track-manager addresses, the
track managers become the primary recipients; if there are no recipients at
all, it logs that and sends nothing.

SReview does not ship an IRC bot. Use the command action to call your own
bot, webhook, or chat integration with the talk title and URL. That keeps the
IRC-specific logic outside SReview.

For a large event, notify the speakers and track managers automatically, but
do not rely on notifications to run the volunteer queue. Volunteers need
accounts and the `/volunteer/list` workflow; the notification addresses are
the speakers and track managers.

## 8. Which documentation to use next

The tutorial ends here, but the system does not. Use these entry points:

- [How-to guides](../how-to/index.md) for task-oriented recipes once they
  are published.
- [Reference](../reference/index.md) for every configuration option,
  command, state, and API endpoint.
- [Developer manual](../developer/index.md) for module internals, the REST
  API, database migrations, and extension work.
- [Installation guide](../how-to/install-single-host.md) for the Debian package layout and
  the gridengine example.
- [Docker quickstart](../quickstart/docker.md) and the
  [cheat sheet](../quickstart/cheat-sheet.md) for a disposable environment
  and the most common commands.
- [State machine](../reference/state-machine.md) when planning review,
  publishing, and failure recovery.

Before the event, run the dry run described above. Measure the transcode
time and the review time. The tutorial lab cannot predict either for your
event.

## Exercise

Plan a deployment for this fictional conference:

> **Riverside DevConf** has three rooms and two days. Each room records six
> hours per day, for about thirty-six one-hour talks. Six volunteers review
> the talks. Videos should be published within forty-eight hours. The
> organisation has an NFS server, an existing web server, one sixteen-core
> server, and two eight-core workers. Speakers have email addresses, and the
> event has an IRC channel.

Write a short plan with these headings:

1. **Shape:** small, medium, or large? Why?
2. **Storage:** what do you use for input, intermediate, and output?
3. **Processing:** one dispatcher or a Distributed Resource Manager? What
   runs at high priority?
4. **Notifications:** email, commands, or both? Who receives what?
5. **Review:** how do the six volunteers divide the talks?
6. **Publishing:** how do the finished files reach the web server?
7. **Backup and recovery:** what do you back up, and what do you test?
8. **Bottleneck:** what is most likely to miss the deadline, and what will
   you do about it?

A reasonable sketch is:

- **Shape:** medium. The event has several rooms and enough transcode work
  to need more than one worker, but it does not need Kubernetes.
- **Storage:** NFS with `direct` for input, intermediate, and output, because
  the workers and web server already share a filesystem.
- **Processing:** one dispatcher submits jobs to a Distributed Resource
  Manager across the three hosts; cutting and previews are high priority,
  transcodes lower.
- **Notifications:** email to speakers and track managers, plus a command
  that posts the talk title and review URL to the IRC channel.
- **Review:** volunteers work in the queue; because the claim query does not
  filter by room, assign the rooms manually or keep the pool coordinated.
- **Publishing:** an upload action copies output to the existing web server;
  `published_headers` confirms that the file is visible. If you add a CDN or
  mirrors, keep the `publishing` state.
- **Backup:** database, configuration, input, and output; restore the
  database and one media file on a scratch instance before the event.
- **Bottleneck:** transcode capacity. Measure a real talk, add workers or
  extend the publishing window, and keep cut/preview jobs ahead of
  transcodes.

## Checkpoint

You should be able to explain:

- why the event shape, not a fixed server count, drives the design;
- when a single host is enough and when shared storage is required;
- why a Distributed Resource Manager is useful for cutting, previews, and
  transcodes;
- why hosts can use different collection implementations or mount paths if
  their relative file names match;
- which storage backends fit which collections, which are read-only, and
  which are production-ready;
- how notifications reach speakers and track managers;
- when to use the `publishing` state for a CDN or mirrored output;
- how crowdsourced review creates a transcode peak and why capacity should
  be elastic;
- why a small volunteer team is still needed to finish unreviewed talks;
- how multiple dispatchers with different `state_actions` can keep the review
  path moving without a scheduler;
- why a dry run days before the event protects the review response rate;
- how volunteers are assigned and where the current room limitation matters;
- what you back up and why the output is still worth backing up;
- the most likely bottleneck for your event and how you will measure it.

## If it went wrong

### Workers cannot see the recordings

They are using local storage while the files are on another host. Move the
collections to a shared filesystem or object store, or run the work on the
host that has the files.

### The transcode queue misses the deadline

Measure a real transcode first. Add workers, give cut and preview jobs
priority, widen the publishing window, or reduce the output profiles. Do not
assume the lab's one-minute synthetic talk predicts production time.

### Notifications are not sent

Check that the state actions call `sreview-notify`, that `urlbase` and the
email settings are configured, and that speakers or track managers have
email addresses. The command action also needs the command and its arguments
to be correct; it runs without a shell.

### Published files are missing

Check `output_subdirs`, the upload action, and `published_headers`. A
successful transcode does not publish anything by itself unless the output
collection is directly served or an upload action runs.

### Speakers were told the video is live before the CDN had it

The `announcing` stage ran without a working `publishing` check. Configure
`eventurl_format` and `published_headers`, keep `publishing` in the state
chain, and confirm that the public URL is available before the announcement.

### Volunteers are overloaded

The queue caps each volunteer at five assigned talks, and the claim query
does not filter by room. Add reviewers, coordinate room assignments
manually, or plan the code change before the event.

### The restore does not produce a working talk

The database and input media were not captured together, or the output was
backed up without the input and configuration needed to regenerate it.
Chapter 10 describes a complete backup and a restore test.

## What you learned

- The event's rooms, recording hours, review capacity, and deadline decide
  the deployment shape.
- A small event can run on one host; several rooms usually need shared
  storage and multiple workers.
- A Distributed Resource Manager lets you prioritize cuts and previews over
  long transcodes.
- Large events add object storage, notifications, volunteers, monitoring, and
  final review. Web replicas and database replication are reliability
  choices, not routine performance requirements.
- `accessmethods` selects storage per collection; different hosts can use
  different implementations or mount paths as long as relative file names
  match.
- S3 is production-used and CI-tested; SFTP is alpha quality; HTTP is
  read-only; direct/NFS is the tested tutorial path.
- Publishing to a CDN or mirrors should use the `publishing` state so the
  announcement is not sent before the video is available.
- Notifications can use email and command actions; IRC is an integration you
  provide, not a built-in backend.
- Crowdsourced review creates a transcode peak during and immediately after
  the event; plan elastic capacity and a small volunteer cleanup team.
- Multiple dispatchers with different `state_actions` can dedicate one
  dispatcher to review-path work while another handles long transcodes.
- Volunteers need accounts and the queue; the claim query does not filter by
  room.
- A dry run days before the event and a restore test are more valuable than a
  paper sizing estimate.

## Where to go next

You have completed the tutorial. Re-run the
[Docker quickstart](../quickstart/docker.md) in a disposable environment,
then use the [installation guide](../how-to/install-single-host.md) and the
[Reference](../reference/index.md) to build the deployment you sketched. The
[How-to guides](../how-to/index.md) and
[Developer manual](../developer/index.md) cover the next level of detail.
