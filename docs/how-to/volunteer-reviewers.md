# Set up volunteer reviewers

**Goal:** create a volunteer account that automatically claims review-ready
talks and sees them in `/volunteer/list`.

**Audience:** event organisers and administrators.

## When to use this

Use this when reviewers should work from a queue instead of opening every
review link manually. Volunteers still review individual talks at `/r/<nonce>`.

For example, Vera, a volunteer reviewer, needs to work through talks for the
event. An administrator creates an account for `vera@example.org`; Vera logs
in and opens `/volunteer/list` to see the assigned talks.

## Prerequisites

- A working SReview web interface.
- An administrator account.
- Talks in state `preview` with no reviewer assigned.
- A way to send the generated password to the volunteer securely.

## Steps

### 1. Open user management

Log in as an administrator and open:

```text
/admin/system/
```

### 2. Create the volunteer

Use the **Create a new user** form. For the example, use:

- **Username (email address):** `vera@example.org`;
- **Name:** Vera Volunteer;
- **Is volunteer:** checked;
- **Is administrator:** unchecked;
- **Limited to room:** choose a room to restrict the admin talk list, or
  leave **All rooms** for no limit. It does not restrict the volunteer claim
  queue.

!!! note "Room-limited volunteer claiming"

    Using the room limit for volunteer claiming would be a possible
    improvement. It is not implemented; Vera can currently be assigned talks
    from every room.

    [This improvement is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/30)

Submit the form. SReview creates the account and shows a generated password
in the confirmation message.

### 3. Send the credentials

Send Vera the email address, the generated password, and the SReview URL
through a secure channel. There is no self-service password reset; an
administrator must reset it from `/admin/system/` if it is lost.

### 4. Log in as Vera

Vera logs in at `/login`. A volunteer session is redirected to:

```text
/volunteer/list
```

Opening that page claims up to five unassigned talks in state `preview`.
Talks already assigned to Vera and still in `preview` or earlier are listed
too.

### 5. Review a talk

The list links each talk to its review page. Vera opens a talk, reviews the
recording, and submits the decision as usual.

## Verify

As Vera:

- `/volunteer/list` loads and shows at least one talk;
- each talk has a review link;
- opening a link shows the review page.

As an administrator, confirm the assignment in the database:

```sql
SELECT talks.id, talks.title, users.email
FROM talks
JOIN users ON users.id = talks.reviewer
WHERE talks.state = 'preview' AND users.email = 'vera@example.org';
```

## Roll back

Clear Vera's assignments, then delete the account:

```sql
UPDATE talks
SET reviewer = NULL
WHERE reviewer = (SELECT id FROM users WHERE email = 'vera@example.org');
```

```bash
sudo sreview-user --action=delete -u vera@example.org
```

Reset Vera's password instead if the account should remain.

!!! note "Releasing assigned talks"

    A volunteer cannot release assignments from the web interface, and there
    is no administrator control to clear them.

    A global **Release all my reviews** button on `/volunteer/list` is
    planned. It will clear all of the volunteer's assignments at once and then
    tell them to open `/volunteer/list` again to request new reviews. An
    administrator reassignment control is a follow-up.

    A per-talk release is not planned because unpopular talks could be left
    unclaimed.

    Until this exists, use the SQL above to clear an assignment.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/31)

## Notes

- A volunteer is assigned at most five talks at a time.
- Only unassigned talks in `preview` are claimed automatically.
- A talk disappears from the list when it moves past `preview`.
- The review controller does not verify that the logged-in user is the
  assigned reviewer; the assignment is a queue-management aid.
- Review links are bearer capabilities; do not post them publicly.
- Tested on Debian 13 (Trixie) with SReview 0.11.1-1 on 2026-12-09: account
  creation through `/admin/system/adduser`, volunteer login redirect,
  `/volunteer/list` claiming an unassigned preview talk, and the review link.

## Related

- [Volunteer workflow](../reference/web-ui/volunteer-workflow.md)
- [Reviewing a talk](../reference/web-ui/review-workflow.md)
- [Authentication](../reference/web-ui/authentication.md)
- [Single-host installation](install-single-host.md)
