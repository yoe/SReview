# Review troubleshooting

**Audience:** administrators who investigate broken talks or help reviewers
who are stuck.

This page documents the review controller's behaviour in detail: what each
decision stores, how corrections accumulate, and how to recover a talk that
was marked broken or corrected incorrectly. Reviewers should read the short
[reviewing a talk](review-workflow.md) page instead.

## Decisions and their effects

| Decision | Form values | Effect |
|---|---|---|
| Approve | `video_state=ok` | Requires a non-zero correction serial. Progress becomes `done`; the state stays `preview`, and the dispatcher advances to `transcoding`. |
| Report problems | `video_state=not_ok` | Stores corrections, sets state `waiting_for_files`, and sets progress `done`. The dispatcher cuts and previews the talk again. |
| Mark broken | `video_state=other`, `broken=yes` | Stores the comment, sets state `broken`, and does not release the talk. |
| No usable audio | `audio_channel=3`, `no_audio_options=no` | Sets state `broken` and records `The audio is broken; the talk should not be released.` |
| Restore original | `complete_reset=1` | Clears everything except the serial correction, increments the serial, and sets state `cutting`. |

Approval is rejected while the correction serial is `0`. The controller
decrements the serial before marking approval done, so approval does not
create a correction round.

For the code-level storage, commit path, and `SReview::Talk` methods, see
[Corrections, flags, and active stream](../../developer/lifecycle/corrections-and-flags.md).

## Correction storage

The review form can set:

| Correction | Meaning |
|---|---|
| `offset_start` | Seconds to add to the start time. Accumulates over rounds. |
| `offset_end` | Seconds to add to the end time. Accumulates over rounds. |
| `offset_audio` | Audio/video sync offset in seconds. Accumulates over rounds. |
| `audio_channel` | `0` mixer audio, `1` camera audio, `2` both mixed. |
| `length_adj` | Net duration change, recomputed as `offset_end - offset_start` on submission. |
| `serial` | Review-round counter. |

When corrections are submitted, SReview commits all correction pairs,
records the comment in `commentlog` with the current state, and sets the
state to `waiting_for_files`.

Corrections are cumulative. A start offset of `10` followed by another `5`
results in `15`, not `5`. To undo a chain of corrections, use “restore
original” rather than adding reverse values.

## Conflict handling

The form carries the serial it was rendered with. If the stored serial no
longer matches, the update returns HTTP 409 and changes nothing. The reviewer
must reload the page.

## Broken talks

A talk can become `broken` because:

- a reviewer checked “other brokenness” and marked it broken;
- no audio channel was usable and the reviewer chose not to publish;
- an administrator moved it to `broken` through the administration tools or
  API.

The `/admin/brokens` page lists talks in `broken` or a later state and shows
their comments. The review page link is available from that table.

!!! bug "The broken-talks view omits trackless talks"

    `/admin/brokens` currently joins the `tracks` table without a left join,
    so a talk without a track is omitted even when its state is `broken` or
    later. Such a talk cannot be opened from that view.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/32)

Comments are stored in `commentlog`. The `talks.comments` column is a legacy
alternate field used only by legacy pages, not by the current workflow. To
inspect the history:

```sql
SELECT logdate, state, comment
FROM commentlog
WHERE talk = <talkid>
ORDER BY logdate;
```

## Recovering a broken or badly corrected talk

1. Read the comments in `/admin/brokens` and in `commentlog`.
2. Check the talk state and progress in the overview or database.
3. Check that the raw files for the room and time window still exist.
4. If the source is usable but the corrections are wrong, use “restore
   original” on the review page. This clears the corrections and sets the
   talk to `cutting`.
5. If the recording is genuinely unusable, leave the talk in `broken`, or
   move it to another terminal administrative state such as `lost`,
   `needs_work`, or `uninteresting`. Do not use `ignored` for a talk that is
   still in the schedule: schedule import reserves that state for talks that
   disappear, and restores them to `waiting_for_files` when they reappear.
6. If a broken talk should be reviewed again, move it back to `preview`
   through the administration tools or API, then send a new notification.

A talk that has already been published and needs to be taken down goes
through `remove`, not `broken`. See
[cleanup and removal](../media-processing/cleanup.md).

## Diagnosing the preview

The review page loads `GET /r/<nonce>/data`, which returns:

| Field | Meaning |
|---|---|
| `start`, `end` | Corrected start and end times. |
| `start_iso`, `end_iso` | ISO 8601 forms of the same times. |
| `filename` | Relative path of the main preview file. |
| `room` | Room name. |
| `video_gaps` | Detected gaps in the recording coverage. |
| `pre_window_length` | Length of the preroll window. |

If `start` or `end` is wrong but the correction values look correct, check the
talk's raw file coverage and the cut output.

## State flow

```text
preview --approve--> preview (progress done) --> transcoding
preview --correct--> waiting_for_files --> cutting --> generating_previews
preview --broken---> broken
preview --reset----> cutting
```

## Symptom, cause, and fix

| Symptom | Likely cause | Fix |
|---|---|---|
| Approval is rejected | Correction serial is `0` | Submit start/end corrections first. |
| Update returns 409 | Another reviewer changed the talk | Reload and review again. |
| Corrections seem ignored | They are cumulative, or the cut has not run | Inspect the stored values and the dispatcher/state. |
| Preview unchanged after corrections | `cutting` or `generating_previews` failed | Check the state, progress, and command output. |
| Talk stuck in `waiting_for_files` | Raw files are missing or detection has not matched them | Check `raw_files`, detection, and the time window. |
| Broken talk has no explanation | The no-audio path was used, or the comment was not saved | Inspect `commentlog` and the talk's comments. |
| A talk marked `ignored` returns to `waiting_for_files` | Schedule import restores ignored talks that reappear in the schedule | Use `uninteresting`, `lost`, or `needs_work` for a scheduled talk that should not be processed. |
| Preview does not play | Missing preview file or wrong `preview_exten` | Check `pubdir`, `vid_prefix`, and `preview_exten`. |
| Audio samples are missing | Cut output is incomplete | Re-run the cut. |
| Credit slides are missing | Templates or title generation failed | Check templates and `sreview-titles`/transcoding. |

## Configuration

| Option | Effect |
|---|---|
| `preview_exten` | Extension used for the preview video. |
| `pubdir`, `vid_prefix` | Intermediate collection and URL prefix for preview files. |
| `review_template` | `full` or `confirm`; defaults to `confirm` for injected talks. |
| `template_format` | Image or video credit previews. |
| `dbistring`, `event` | Database and event served by the application. |

## See also

- [Manage talk review states](../../how-to/manage-review-states.md)
- [Reviewing a talk](review-workflow.md)
- [Web routes](routes.md)
- [Cleanup and removal](../media-processing/cleanup.md)
- [Cutting](../media-processing/cutting.md)
- [Previews](../media-processing/previews.md)
- [State machine](../state-machine.md)
