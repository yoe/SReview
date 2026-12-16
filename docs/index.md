# SReview documentation

SReview is a video review and transcoding system. It imports an event
schedule, detects recordings, produces review previews, lets reviewers correct
the cut, and transcodes approved talks into publishable files.

## Start here

- [TL;DR / Quickstart](quickstart/index.md) — the shortest tested path to a
  reviewed and transcoded talk.
- [Tutorial](tutorial/index.md) — the full pipeline explained from first
  principles.
- [Reference](reference/index.md) — configuration, commands, states, storage,
  media processing, deployment, and operations.
- [How-to guides](how-to/index.md) — task-oriented operational recipes.
- [Developer manual](developer/index.md) — architecture, APIs, testing, and
  extension guidance.

## Common tasks

- [Install SReview on a single host](how-to/install-single-host.md)
- [Import a schedule](how-to/import-schedule.md)
- [Configure notifications](how-to/notifications.md)
- [Review a talk](reference/web-ui/review-workflow.md)
- [Publish final videos](reference/media-processing/upload.md)
- [Back up and restore SReview](how-to/backup.md)

## Documentation conventions

**Bold** marks interface labels and emphasis. `Monospace` marks literal
text such as commands, options, paths, filenames, configuration keys,
values, and state names. Shell examples show commands without a prompt
and use `sudo` explicitly where root is required. The generated
[command-line reference](reference/cli/index.md) is the exception: it
uses bold for options and italics for placeholders.

Admonitions carry information you should not miss. Each one has a title,
and its type tells you how to treat it:

!!! note "Background"
    Context that helps you understand the task but is not required to
    complete it.

!!! tip "Shortcut"
    An easier or safer route, or confirmation that a step is low-risk.

!!! warning "Likely mistake"
    Something that commonly goes wrong, or a default that is unsafe
    outside a test setup.

!!! danger "Destructive"
    An action that can delete data, break a working system, or publish
    something you cannot easily undo.

!!! bug "Known defect"
    Current behaviour that differs from what the rest of the documentation
    leads you to expect.

??? example "Worked example"
    A longer example, complete file, or extended walkthrough. Expand it to
    read the details.

## Project

- [Source repository](https://salsa.debian.org/debconf-video-team/sreview)
- [Documentation source](https://salsa.debian.org/debconf-video-team/sreview/-/tree/main/docs)
- [License](https://www.gnu.org/licenses/agpl-3.0.html)
