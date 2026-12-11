# Manage talk review states

**Goal:** understand and manage talks in exceptional review states, and
communicate clearly with the people reviewing them.

**Audience:** system administrators and event organisers.

## When to use this

Use this when a talk cannot follow the normal review path: the recording is
unusable, the content is not worth publishing, or the talk disappeared from
the schedule. The state you choose controls whether SReview processes the
talk, ignores it, or leaves it for a human.

State changes are made through the administrator **overview** page. Open
`/overview`, find the talk, choose **Edit**, and change **State** or
**Progress**. Do not use scripts or direct database updates for routine
review-state changes.

## Steps

### 1. Understand the states

| State | Meaning | What happens next |
|---|---|---|
| `broken` | The recording cannot currently be used, or a reviewer found a problem that needs an administrator. | Stops normal processing. A reviewer can return it to an editable state. To recover, an administrator should move it to `cutting` to re-cut rather than jumping directly to `preview`. |
| `needs_work` | The recording may be recoverable with significant manual work. | Stops normal processing until someone intervenes. |
| `lost` | The recording is permanently unusable. | Terminal; SReview will not process it. |
| `uninteresting` | The scheduled item has no useful content, such as a break, lunch, or opening ceremony. | Terminal; keeps it out of the review and publishing pipeline. |
| `ignored` | Import-managed state for a talk that is absent from the current schedule. | A later schedule import restores it to `waiting_for_files` if it reappears. |

SReview does not process talks in `broken`, `needs_work`, `uninteresting`, or
`lost`. These states classify a talk for after-the-fact analysis of recording
quality or team performance; they do not make SReview do anything further.

A reviewer can return a `broken` talk to an editable state, for example by
submitting corrections or using the review reset. `needs_work`,
`uninteresting`, and `lost` can only be changed by an administrator.

When moving a talk out of `broken`, `needs_work`, `uninteresting`, or `lost`,
choose `cutting` rather than jumping straight back to `preview`. A reviewer
marking a talk broken increases the correction serial; existing video links
point at the older serial and stop being valid. Re-cutting creates a fresh
preview and new links.

Use `uninteresting` rather than `ignored` for a scheduled talk that should
not be processed. `ignored` belongs to schedule import; using it for a talk
that is still in the schedule means the next import will undo your change.

Do not use `broken` for a video that has already been published. Use the
final-review unpublish path or the `remove` state; see
[Cleanup and removal](../reference/media-processing/cleanup.md).

### 2. Communicate with reviewers

State changes work best when the reason is recorded. Reviewers and
administrators should leave a comment when they mark a talk broken, request a
re-cut, or decide that a recording is unusable.

#### The review comment field

The review page has a comment field. A submitted decision stores its comment
in `commentlog` together with the talk and the state at submission time.
Comments are cumulative history, not a single editable field.

Opening the talk's review page shows all comments in the web interface,
including older entries. The SQL query is useful when working outside the UI,
scripting, or when the review page cannot be opened.

Read the history:

```bash
sudo -u postgres psql -d sreview <<'SQL'
select logdate, state, comment
from commentlog
where talk = 1
order by logdate;
SQL
```

The legacy `talks.comments` column is not the current review comment store.
Use `commentlog` for the review history.

#### Reply with `sreview-reply`

`sreview-reply` sends an email reply to the recipients recorded for a talk's
notification and can add the reply as a new comment:

```bash
sreview-reply <nonce>
```

It opens an editor with the most recent review comment and instructions.
Lines after the `#----` marker are stored in `commentlog`; the non-comment
text is sent to the recipients from the `mailers` view. Put `ABORT` in the
reply to cancel without sending or storing.

Requirements:

- `email_from` must be configured.
- A working mail transport is needed.
- The command requires an interactive editor through `sensible-editor`; use
  it from a terminal or an email client, not from the dispatcher.

`sreview-reply` does not change the talk state or progress. It is a
communication tool, not a recovery action.

### 3. Reset a review submitted incorrectly

When a reviewer submitted wrong start/end or audio corrections, or approved a
bad preview, choose the recovery path based on the current state:

- **Still in `preview` or `broken`:** open the review page and use **Restore
  original**. This clears the accumulated corrections and sets the state to
  `cutting`, so the talk is cut and previewed again.
- **Already in `transcoding`, `uploading`, or later:** open the overview as an
  administrator and set the state to `cutting`. Do not try to undo corrections
  by entering reverse values; corrections are cumulative.
- **Already published:** use the unpublish/remove path first. Moving a
  published talk to `broken` does not remove the video.

!!! warning "Changing state does not stop state jobs"

    Changing a talk's state does not interrupt a job that is already running
    for the previous state. State jobs are also not guaranteed to check the
    talk's current state before performing their actions.

    Before changing the state in the web interface, abort any running job for
    the talk.

    If a Distributed Resource Manager (DRM) is used, also remove jobs that are
    queued but not yet running.

A reset or a broken review can change the correction serial, so existing
review or video links may stop pointing at the current material. Re-cutting
creates a fresh preview and new links.

### 4. Check before changing a state

Before moving a talk, confirm:

- the talk ID, title, event, and room;
- its current state and progress;
- the latest `commentlog` entries and the reviewer's reason;
- whether raw files still overlap the talk, and whether the cut or preview
  output exists;
- the correction history: corrections are cumulative, and a wrong correction
  is better cleared with “restore original” than by adding reverse values;
- whether the talk has already been published. If so, use the unpublish path,
  not `broken`.

For a broken talk, `/admin/brokens` is a useful shortcut, but the overview is
the authoritative admin view. Use the overview if a talk is not listed there.

After changing a state, check the dispatcher and the talk's progress. A state
with no matching `state_actions` entry waits indefinitely. A published or
transcoded talk that is reset can re-enter the processing pipeline, so make
sure that is what you want.

## Verify

After a state change or reply, check the database and the overview:

```bash
sudo -u postgres psql -d sreview <<'SQL'
select id, title, state, progress
from talks where id = 1;

select logdate, state, comment
from commentlog where talk = 1 order by logdate;
SQL
```

For `sreview-reply`, also confirm that the message reached the recipients;
for a local exim setup, inspect `/var/mail/<user>` or the MTA log. The reply
text should appear as a new `commentlog` row.

## Roll back

Change the talk back through the overview if the new state was wrong. State
changes can have side effects: resetting a processed talk can re-run cutting,
transcoding, or publishing, and sent email cannot be recalled.

`commentlog` entries are history. Do not delete them to “undo” a state change;
add a new comment explaining the correction.

## Notes

- `broken` is for a recording that needs attention, not a permanent verdict.
  Use `lost` only when the recording truly cannot be recovered.
- `uninteresting` is for scheduled content with no useful video. `ignored` is
  reserved for schedule import and is restored automatically.
- `needs_work` is useful when the recording is recoverable but requires manual
  intervention; it keeps the talk out of the normal queue.
- Review links are bearer capabilities. Anyone with `/r/<nonce>` can review a
  talk; treat the link as a secret unless anonymous review is intended.
- The overview edit dialog is the supported path for administrative state
  changes. Avoid ad-hoc scripts or direct database updates unless the overview
  cannot express the change.
- Tested on Debian 13 with SReview 0.11.1-1. The `commentlog` and
  `sreview-reply` path was exercised with a scripted editor: the reply was
  delivered to the speaker address and stored as a new comment. The review
  page's complete-reset action was exercised and set a preview talk to
  `cutting`. The overview page remains the documented path for the other
  state changes.

## Related

- [Talk and job states](../reference/state-machine.md)
- [Review troubleshooting](../reference/web-ui/review-troubleshooting.md)
- [Reviewing a talk](../reference/web-ui/review-workflow.md)
- [`sreview-reply`](../reference/cli/sreview-reply.md)
- [Configure notifications](notifications.md)
- [Cleanup and removal](../reference/media-processing/cleanup.md)
