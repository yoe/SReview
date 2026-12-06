# Tutorial

**Audience:** speakers, event organisers, volunteer reviewers, and system
administrators. The tutorial assumes no prior SReview knowledge.

This is the sequential learning path. It explains the SReview pipeline
from a schedule and raw recordings through review to published output, and
then shows how to operate and adapt an installation. Read the chapters in
order; later chapters assume the vocabulary and the lab from earlier ones.

The [Docker quickstart](../quickstart/index.md) is the short path. Use the
tutorial when you want to understand what the quickstart did and why.

## The running example

The tutorial follows one small conference:

- **Otto**, an event organiser, owns the event, schedule, rooms, and review
  queue.
- **Anne**, a system administrator, runs the installation, storage, and
  backups.
- **Sammy**, a speaker, reviews Sammy's own talk.
- **Vera**, a volunteer reviewer, reviews talks assigned to them.

The tested lab uses the event name `testevent` and starts with one room and
one talk, **A quickstart talk**. Later chapters add a second room, more
talks, a delayed recording, and a recording with a problem to correct.

Using one event and one set of names keeps the examples consistent. The
sample data is synthetic; do not use real conference media for the
exercises.

## Prerequisites

- A Linux shell and a web browser.
- Docker with Compose and `ffmpeg` for the quickstart lab, or an existing
  disposable SReview test instance.
- About ten minutes for chapter 1. Chapter 2 takes longer because it builds
  and starts the lab. Chapter 3 is short once the lab is running. Chapter 4
  is mostly reading and one import. Chapter 5 adds recordings and runs
  detection. Chapter 6 runs the dispatcher and produces previews. Chapter 7
  reviews and approves a talk. Chapter 8 inspects the final output and the
  publishing options. Chapter 9 covers administration. Chapter 10 keeps the
  system running, backs it up, and upgrades it. Chapter 11 adapts the design
  to a real event. Work through the hands-on chapters at your own pace.

The lab is disposable. The quickstart's `reset.sh` removes its Docker
database volume and lab directory, so do not keep anything important there.

## How to use this tutorial

1. Read the chapter's goal and concepts before running anything.
2. Run the commands in the order shown.
3. Compare your result with the chapter's **Expected result**.
4. Use the **Checkpoint** to confirm that the chapter worked.
5. Keep the same event, room, and talk names; later chapters assume them.

Commands are shown in fenced blocks. A command that needs a value you must
choose uses angle brackets, such as `<nonce>`. The quickstart lab paths are
under `docs/examples/quickstart/quickstart-lab/`.

## Chapter plan

| Chapter | Title | Status |
|---|---|---|
| 1 | [What is SReview?](01-what-is-sreview.md) | Available |
| 2 | [Set up a lab](02-lab-setup.md) | Available |
| 3 | [Create an event, room, and admin user](03-config-event-admin.md) | Available |
| 4 | [Import a schedule](04-import-schedule.md) | Available |
| 5 | [Add recordings and run detection](05-recordings-detection.md) | Available |
| 6 | [Cutting and previews](06-cutting-previews.md) | Available |
| 7 | [Reviewing a talk in the web interface](07-review-web-ui.md) | Available |
| 8 | [Transcoding and publishing](08-transcoding-publishing.md) | Available |
| 9 | [Administration](09-administration.md) | Available |
| 10 | [Running the system](10-running-the-system.md) | Available |
| 11 | [Adapting to a real event](11-adapting-to-a-real-event.md) | Available |

Chapters 1 through 11 are published. The tutorial is complete; the
How-to guides, Reference, and Developer manual carry on from here.

## Where to go next

- [Chapter 1: What is SReview?](01-what-is-sreview.md)
- [Chapter 2: Set up a lab](02-lab-setup.md)
- [Chapter 3: Create an event, room, and admin user](03-config-event-admin.md)
- [Chapter 4: Import a schedule](04-import-schedule.md)
- [Chapter 5: Add recordings and run detection](05-recordings-detection.md)
- [Chapter 6: Cutting and previews](06-cutting-previews.md)
- [Chapter 7: Reviewing a talk in the web interface](07-review-web-ui.md)
- [Chapter 8: Transcoding and publishing](08-transcoding-publishing.md)
- [Chapter 9: Administration](09-administration.md)
- [Chapter 10: Running the system](10-running-the-system.md)
- [Chapter 11: Adapting to a real event](11-adapting-to-a-real-event.md)
- [Docker quickstart](../quickstart/docker.md), if you want to run the
  pipeline now.
- [Reference](../reference/index.md), for lookup material.
- [How-to guides](../how-to/index.md), for task-oriented recipes once they
  are published.
- [Developer manual](../developer/index.md), for internals and APIs.
