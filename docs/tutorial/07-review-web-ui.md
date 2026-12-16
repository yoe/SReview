# 7. Reviewing a talk in the web interface

**Goal:** complete a full human review: submit the required first round,
re-cut the talk, approve the new preview, and let the dispatcher transcode it.

Chapter 6 left the quickstart and workshop talks in `preview` and the late
second talk waiting. This chapter reviews the quickstart talk. The workshop
can be reviewed the same way; the second talk remains the incomplete example.

## 1. Who reviews

Review links are the same regardless of who opens them:

- **Anonymous reviewer:** follows a review URL that contains the talk nonce.
  The URL itself does not require authentication. The `anonreviews`
  configuration controls whether the overview makes those links
  discoverable without logging in.
- **Volunteer reviewer:** logs in and lands on `/volunteer/list`. The list
  gives them a capped queue of up to five talks. It claims unassigned talks
  in `preview` under a database lock, so two volunteers do not get the same
  talk. Assigned talks at or before `preview` stay in the queue. When an
  approved talk leaves `preview` (the dispatcher moves it to `transcoding`),
  reloading the list claims another unassigned `preview` talk to refill the
  queue. If the dispatcher is not running, the approved talk can still hold
  a slot at `preview` with progress `done`. A user account can also carry a
  room assignment; the list's claim query itself does not filter by room.
- **Speaker or organiser:** follows the link from a notification. The
  [quickstart's configuration section](../quickstart/docker.md) covers
  `anonreviews`; [`sreview-notify`](../reference/cli/sreview-notify.md)
  sends review URLs.
- **Administrator:** can review any talk and use the overview.

The volunteer list is available to any logged-in account, not only
`isvolunteer` users. A volunteer account is redirected there and cannot use
the administration pages; a non-volunteer account can also open it. Content
that needs no credentials remains available to everyone.

!!! note "Room-limited volunteer claiming"

    Applying the room limit to the claim query would be a possible
    improvement. It is not implemented; a room-limited volunteer can currently
    receive talks from every room.

    [This improvement is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/30)

!!! note "Releasing assigned talks"

    A volunteer cannot release assignments from the web interface, and there
    is no administrator control to clear them.

    A global **Release all my reviews** button on `/volunteer/list` is
    planned. It will clear all of the volunteer's assignments at once and then
    tell them to open `/volunteer/list` again to request new reviews. An
    administrator reassignment control is a follow-up.

    A per-talk release is not planned because unpopular talks could be left
    unclaimed.

    Claimed talks are assigned uniquely and cannot go to another reviewer while
    assigned. Until this exists, an administrator can clear the assignment in
    the database:

    ```sql
    UPDATE talks SET reviewer = NULL WHERE id = <talkid>;
    ```

    The next volunteer-list load can then claim the talk. With a small
    volunteer pool this is manageable, but administrators should monitor it.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/31)

The lab uses the administrator account. The review URL still uses the talk
nonce, not a login check. Recall from chapter 1 that this nonce is a stable
random identifier, not a cryptographic one.

## 2. Open the review page

Open <http://127.0.0.1:3000/overview> and choose **A quickstart talk**, or
open:

```text
http://127.0.0.1:3000/r/<nonce>
```

The page shows:

- the main preview;
- pre and post context previews;
- the credit images created from `title.svg`;
- audio-channel players;
- the correction form, comments, and the release choices.

The lab has no pre-context video because its recording starts at the talk.
The post preview is present. Use the main and post videos to check the
boundaries.

## 3. The required first review round

The release option is disabled until at least one correction round exists.
The first round is where a reviewer establishes the boundaries and audio
choices.

For the sample, the boundaries are already correct. Complete a round by
selecting **The video has problems**, leaving the start and end times marked
OK, selecting **Audio channel 0**, and leaving audio/video sync as OK. Submit
the form.

This records a correction serial and queues a re-cut. The talk changes to
`waiting_for_files` with progress `done`.

If you want to practise a boundary correction, use the start or end control
on the review page to choose a slightly different point before submitting.
The sample is synthetic, so choose a value you can verify in the new review
round. Leaving the boundaries OK still satisfies the required first round.

### Other correction fields

- **Start and end:** set from the main or context videos. The new values
  become `offset_start`/`offset_end` corrections and change the cut.
- **Audio offset:** adjusts A/V sync. Positive delays audio; negative delays
  video. The value is applied on the re-cut.
- **Audio channel:** chooses channel 0 (main), 1 (backup), or 2 (mixed).
  Listen to the players first; the sample is synthetic, so channel 0 is the
  sensible choice.
- **Comments:** stored in the comment log and shown on later reviews.
- **Other brokenness:** marks the talk `broken` for an administrator. The
  `needs_work`, `lost`, and `ignored` states are administrative.

## 4. Re-cut the talk

Run the dispatcher again:

```bash
docker compose exec worker timeout 120 sreview-dispatch
```

The quickstart talk moves from `waiting_for_files` through `cutting` and
`generating_previews` and returns to `preview`. The review serial increments,
so the new preview has a new path. The workshop and the second talk are not
changed.

Check the states:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks order by starttime;"
```

Reload the review page. The new preview is at the next serial, and the
release option is enabled.

## 5. Approve for release

Select **Perfect! Please release it to the world** and submit. The talk stays
in `preview` with progress `done`; the dispatcher will move it to
`transcoding`.

Run the dispatcher until the talk reaches `done`:

```bash
docker compose exec worker timeout 300 sreview-dispatch
```

The lab's `state_actions` skip the optional post-transcode stages
(`fixuping`, `uploading`, `publishing`, `notify_final`, `finalreview`,
`announcing`, `transcribing`, and `syncing`). The transcode runs and the talk
ends in `done`.

Check:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks order by starttime;"
```

The quickstart talk should be `done`. The workshop is still `preview`; the
second is still `waiting_for_files` with progress `running`.

The output file is under the lab's output collection:

```text
docs/examples/quickstart/quickstart-lab/output/testevent/main/2026-06-01/quickstart-talk.webm
```

Chapter 8 inspects the output and explains transcoding profiles and metadata.

## 6. Final review and unpublishing

A production deployment may enable a final review after transcoding. The
reviewer then gets a `/f/<nonce>` page, can approve the published video, or
request unpublishing, which moves the talk through `remove` and `removing`.

The lab skips final review through `state_actions`, so you will not see that
page here. The states and transitions are in the
[state machine reference](../reference/state-machine.md).

## Exercise

1. Confirm that the quickstart talk is in `preview`.
2. Complete the first review round. Use audio channel 0; optionally change
   one boundary.
3. Run the dispatcher and confirm that the talk returns to `preview` with a
   new serial.
4. Approve the new preview.
5. Run the dispatcher until the talk is `done`.
6. Confirm that the output file exists.
7. Confirm that the workshop is still `preview` and the second talk is still
   incomplete.

## Checkpoint

You should be able to show:

- a first review round recorded in `corrections`;
- the quickstart talk returning to `preview` after a re-cut;
- an incremented review serial;
- approval followed by `transcoding` and `done`;
- the output file in the output collection;
- the workshop still awaiting review;
- the second talk still waiting with progress `running`.

## If it went wrong

### The release option is disabled

SReview requires one correction round before release. Complete the first
round. If you already did, reload the page; the serial may have changed.

### The review form refuses the submission

Check that the page is still in `preview` and that the serial hidden field
matches the current serial. A talk that another reviewer changed returns a
conflict; reload and review the new preview.

### The re-cut does not appear

Run the dispatcher again. Check that the talk's progress is `done` after the
review submission. Per-state logs are in
`docs/examples/quickstart/quickstart-lab/script-output/`.

### The transcode does not finish

Inspect `trans.<id>.err` in the script-output directory. The first transcode
is the slow step. If the talk is still `transcoding`, the dispatcher may
still be waiting on it.

### Final review is missing

The lab skips it intentionally. A production deployment configures
`finalreview` and its notifications through `state_actions` and
`notify_final_actions`.

### The second talk has no review page

It has no preview because its late recording only partially covers the talk.
Chapter 5 explains the manual move to `cutting` if the available material
should be processed.

## What you learned

- Review links use a nonce and do not require authentication; the overview
  and volunteer list decide how people find them.
- The review page combines main and context videos, credit images, audio
  channels, corrections, and comments.
- SReview requires a correction round before release.
- Corrections cause a re-cut with a new serial; the reviewer then approves
  the new preview.
- Approval sends the talk through transcoding to `done`.
- Final review and unpublishing are production workflow steps; the lab skips
  them.

## Next

Chapter 8 inspects the transcoded output, profiles, credits, metadata, and
the alternative no-transcode path. The [quickstart](../quickstart/docker.md)
shows the same review flow in a shorter form.

Keep the lab, the approved quickstart talk, and the remaining preview and
incomplete talks for the next chapter.
