# Final review

**Audience:** final reviewers and administrators who approve a finished
transcode for release.

The final-review page is served at `/f/<nonce>`. It shows the finished video
for each output profile and asks for a release decision.

## What the page shows

- Talk title, speakers, date, and room.
- One video player per entry returned by `$talk->output_video_urls`.
- A final-review checklist.
- An optional comment field and the previous comments.

Each player uses `output_video_url_format` to build its URL. If
`output_video_url_format` is unset, the page has no video players even though
the decision form still works.

## What to check

1. The video starts at the right time.
2. The end is correct and the transcode completed.
3. The titles match the talk.
4. The titles render correctly.

## Decisions

| Decision | Result |
|---|---|
| Release the video | Progress becomes `done`; the state stays `finalreview`, and the dispatcher advances to `announcing`. |
| The video has problems | The state becomes `remove`; the removal flow unpublishes the video and returns the talk to `waiting_for_files`. |

The decision form carries the talk's correction serial. If another reviewer
changed the talk first, the update is rejected and must be reloaded.

Comments are optional, and the page shows the previous comments. A comment
submitted with the decision is currently not saved to `commentlog` or shown to
later reviewers.

!!! bug "Final review comments are not persisted"

    A submitted final-review comment should be added to `commentlog` before the
    state change and shown to later reviewers.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/51)

## State flow

```text
publishing -> notify_final -> finalreview
finalreview --release--> finalreview (progress done) -> announcing
finalreview --problem--> remove -> removing -> waiting_for_files
```

A problem at final review does not go back to `cutting` or `preview`; it goes
through the removal states. Use the review workflow again if the talk needs a
new cut after removal.

## Page variants

The controller decides what to show from the talk state:

| State | Variant |
|---|---|
| `finalreview` | Normal final-review form. |
| After `finalreview`, before `done` | “Working” status page. |
| `remove` or `removing` | “Working” status page. |
| Any other state for an administrator | Normal form with an administrator warning. |
| Any other state for a normal reviewer | “Done” status page. |

## Configuration

| Option | Effect |
|---|---|
| `output_video_url_format` | Mojo template that builds each player URL. Receives `$talk`, `$exten`, and `$year`. |
| `finalhosts` | Additional hosts allowed by the page's `media-src` CSP directive. |
| `dbistring`, `event` | Database and event served by the application. |

The default `output_video_url_format` is unset, so configure it before relying
on the final-review players.

## Common failures

- **No video players appear.** Set `output_video_url_format`.
- **The video player is blocked by CSP.** Add the video host to `finalhosts`.
- **The update is rejected.** Another reviewer changed the talk; reload the
  page.
- **The page shows “working”.** The talk has moved past `finalreview` or is
  being removed.
- **Release does not announce anything.** The `announcing` state action must
  run `sreview-notify announce`.
- **Unpublish does not remove the file.** Check `remove_actions`,
  `published_headers`, and `eventurl_format`.

## See also

- [Unpublish a video after final review](../../how-to/unpublish-video.md)
- [Reviewing a talk](review-workflow.md)
- [Web routes](routes.md)
- [Released metadata](released-metadata.md)
- [Cleanup and removal](../media-processing/cleanup.md)
- [Notifications](../notifications/index.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 9: Administration](../../tutorial/09-administration.md)
