# Volunteer workflow

**Audience:** volunteers who review talks, and administrators who manage the
review queue.

Volunteers log in through `/login`. A volunteer session is redirected to
`/volunteer/list` instead of the normal overview.

## Automatic claiming

Opening `/volunteer/list` claims talks automatically:

1. SReview selects the talks already assigned to this volunteer whose state
   is `preview` or earlier.
2. If fewer than five talks are assigned, it selects unassigned talks in
   state `preview`, up to the five-talk limit.
3. It assigns those talks to the volunteer and lists them all.

The selection uses a transaction and `FOR UPDATE`, so two volunteers opening
the list at the same time do not claim the same talk.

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

Opening a review link takes the volunteer to `/r/<nonce>` and the normal
[review workflow](review-workflow.md).

There is no explicit “claim” or “release” button. Revisiting
`/volunteer/list` claims more unassigned preview talks when the volunteer has
fewer than five, and drops talks that have moved past the preview states.

!!! note "Releasing assigned talks"

    A volunteer cannot release assignments from the web interface, and there
    is no administrator control to clear them.

    A global **Release all my reviews** button on `/volunteer/list` is
    planned. It will clear all of the volunteer's assignments at once and then
    tell them to open `/volunteer/list` again to request new reviews. An
    administrator reassignment control is a follow-up.

    A per-talk release is not planned because unpopular talks could be left
    unclaimed.

    Until this exists, an administrator has to clear `talks.reviewer` in the
    database.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/31)

## Limits and behaviour

- A volunteer is assigned at most five talks at a time.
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

## Common failures

- **A volunteer sees an empty list.** There are no unassigned talks in
  `preview`, and no talks are already assigned to that volunteer.
- **A talk does not appear.** It has moved past `preview`, or it is assigned
  to another volunteer.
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
