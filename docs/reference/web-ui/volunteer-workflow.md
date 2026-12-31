# Volunteer workflow

**Audience:** volunteers who review talks, and administrators who manage the
review queue.

Volunteers log in through `/login`. A volunteer session is redirected to
`/volunteer/list` instead of the normal overview.

## Automatic claiming

Opening `/volunteer/list` claims talks automatically:

1. SReview selects the talks already assigned to this volunteer whose state
   is `preview` or earlier.
2. If fewer than five of those talks are in state `preview`, it selects
   unassigned talks in state `preview`, up to the five-talk limit.
3. If the unassigned talks do not fill the limit, it selects talks in state
   `preview` that are assigned to inactive users. See
   [Talks of inactive users](#talks-of-inactive-users).
4. It assigns the selected talks to the volunteer and lists them together
   with the talks from step 1.

The selection uses a transaction and `FOR UPDATE SKIP LOCKED`, so two
volunteers opening the list at the same time claim different talks.

The claim query does not filter by the volunteer's room. An account with a
room restriction can still claim unassigned `preview` talks from every room.

!!! note "Room-limited volunteer claiming"

    Using `users.room` to restrict the claim query would be a possible
    improvement. It is not implemented; the room limit currently affects the
    admin talk list, not volunteer claiming.

    [This improvement is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/30)

## The list page

The page shows a table with:

| Column | Meaning |
|---|---|
| Talk | Link to the review page for the assigned talk. |
| State | Current talk state. |
| (no heading) | **I don't want to review this talk** button for talks in state `preview`. Shown when `volunteer_skip_user` names an existing user. |

Opening a review link takes the volunteer to `/r/<nonce>` and the normal
[review workflow](review-workflow.md).

There is no explicit “claim” button. Revisiting `/volunteer/list` claims
more unassigned preview talks when the volunteer has fewer than five in state
`preview`, and drops talks that have moved past the preview states.

## Talks of inactive users

`users.last_seen` records the last page request a user made while logged in.
A user is inactive when `last_seen` is older than `volunteer_release_after`.

When a volunteer opens `/volunteer/list` and the unassigned talks do not fill
the five-talk limit, SReview assigns talks of inactive users to that
volunteer. Only talks in state `preview` are taken over; talks of an inactive
user in an earlier state stay with that user. Talks assigned to
`volunteer_skip_user` are not taken over.

## Skipping a talk

When `volunteer_skip_user` names an existing user, the **I don't want to
review this talk** button sends `POST /volunteer/skip/:talk`. The talk is
assigned to that user and leaves the volunteer's list.

The skip applies to a talk in state `preview` that is assigned to the
volunteer. For any other talk the list shows “This talk is no longer
assigned to you, or is not waiting for review.” When `volunteer_skip_user`
is unset or names no existing user, the route returns HTTP 403.

## Limits and behaviour

- A volunteer claims new talks until five of their talks are in state
  `preview`. Talks in an earlier state, for example sent back for a re-cut,
  stay assigned to the volunteer and do not count towards the five.
- Only talks in state `preview` are claimed automatically.
- The room limit does not restrict which talks a volunteer can claim.
- Talks already assigned to the volunteer remain listed while their state is
  `preview` or earlier.
- A talk that moves past `preview` disappears from the list.
- The review controller does not verify that the logged-in user is the
  assigned reviewer; the assignment is a queue-management aid, not an access
  control.

## Administration

Administrators can inspect and change the assigned reviewer through the
administration tools or the API. The `reviewer` column in `talks` stores the
user ID.

To give a talk to a different volunteer, change the reviewer assignment and
ask that volunteer to reopen `/volunteer/list`.

## Configuration

The volunteer workflow uses the normal web application configuration:

| Option | Effect |
|---|---|
| `dbistring` | Database connection for users and talks. |
| `event` | Event served by the application. |
| `secret` | Session signing secret. |
| `volunteer_release_after` | PostgreSQL interval after which a user counts as inactive. Default `48 hours`; with `undef` talks are never taken over. |
| `volunteer_skip_user` | Email address of the user who receives skipped talks. Default `undef`, which disables skipping. |

## Common failures

- **A volunteer sees an empty list.** There are no unassigned talks in
  `preview`, and no talks are already assigned to that volunteer.
- **A talk does not appear.** It has moved past `preview`, or it is assigned
  to another volunteer.
- **A talk disappeared from a volunteer's list.** The volunteer was inactive
  for longer than `volunteer_release_after` and another volunteer took the
  talk over, or the volunteer skipped it.
- **A volunteer is sent to `/overview`.** The user does not have the
  volunteer flag.
- **The review link is inaccessible.** Check the talk state and the review
  page's access rules.

## See also

- [Reviewing a talk](review-workflow.md)
- [Review troubleshooting](review-troubleshooting.md)
- [Web routes](routes.md)
- [State machine](../state-machine.md)
- [Tutorial chapter 9: Administration](../../tutorial/09-administration.md)
