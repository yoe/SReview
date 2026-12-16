# 9. Administration

**Goal:** run the review queue as an administrator: manage users and
volunteers, find problem talks, edit talks and their schedule data, handle
corrections and comments, and understand the production-only injection and
final-review paths.

[Chapter 8](08-transcoding-publishing.md) left **A quickstart talk** in
`done`, **A workshop talk** in `preview`, and **A second talk** incomplete.
This chapter uses the `dev@dev.dev` administrator from chapter 2. If you
created Vera in chapter 3, reuse that account; otherwise the exercise
creates it.

## 1. The administrator's pages

Log in at <http://127.0.0.1:3000/> as `dev@dev.dev` with password `dev`.
The login redirects to `/overview`. A non-volunteer account also gets an
**Admin** menu on that page with **Add Talk**, **Admin Area**, and **Log
Out**.

The pages and endpoints used in administration are:

| Page | Purpose |
|---|---|
| `/overview` | The current schedule-management page: filters, talk details, **Add Talk**, and **Edit** for each talk. |
| `/admin` | A read-only talk list grouped by room. |
| `/admin/brokens` | Talks in the problem states, with a review link for each. |
| `/admin/system/` | Create users, reset a password, and change your own password. |
| `/volunteer/list` | The volunteer queue. Any logged-in account can open it. |
| `/released` | JSON metadata for talks that reached `done`. |

Chapter 3 noted that the older `/admin/` pages are being replaced. The
pages above are still the current tools for these tasks. The old
`/admin/schedule/` page is not: its advertised endpoints are not part of the
current workflow. Use `/overview` for talks and the
[REST API](../developer/rest-api.md) for objects the overview does not
manage.

!!! note "The talk selector on `/admin`"

    The `/admin` page groups talks by room and shows a select box. The
    select currently submits back to the list instead of opening the
    selected talk. Use the links on `/overview` or `/admin/brokens`, or
    open a review page directly at `/r/<nonce>`.

## 2. Users, volunteers, and rooms

[Chapter 3](03-config-event-admin.md) defined the account types:

- **Administrator:** can review any talk and use `/admin/system/`.
- **Volunteer:** is redirected to `/volunteer/list` and cannot use the
  administrator pages.
- **Ordinary user:** can log in and use the overview and volunteer list,
  but cannot use `/admin/system/`.
- **Anonymous reviewer:** no account; follows a review link that contains
  the talk nonce.

!!! warning "The volunteer list claims work"

    Loading `/volunteer/list` claims up to five unassigned `preview` talks
    for the logged-in account, including an administrator account. Open it
    only when you intend to review. Chapter 7 explains the cap and the lack
    of a web control to release an assignment.

Open <http://127.0.0.1:3000/admin/system/>. The page has three forms:

- **Create a new user:** email, name, administrator and volunteer flags,
  and an optional room limit.
- **Reset a password:** enter an email address and SReview generates a new
  password.
- **Change my password:** enter the new password twice.

Creating a user does not ask for a password. SReview generates one and
shows it in a flash message. Copy it before you leave the page; if it is
lost, use the reset form.

The room limit stores a room on the user account. For an account that can
open `/admin`, it restricts that talk list to the chosen room. It does not
restrict the volunteer claim query: a volunteer limited to one room can still
be assigned a talk from another room through `/volunteer/list`.
[Chapter 7](07-review-web-ui.md) explains the volunteer queue and the lack of
a web control to release an assignment.

!!! note "Room-limited volunteer claiming"

    Applying the room limit to the claim query would be a possible
    improvement. It is not implemented.

    [This improvement is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/30)

The web interface has no user list, edit, or delete page. Use the
`sreview-user` command from chapter 3 for administrators and ordinary
users, the user form for volunteers, and SQL or the API's write endpoints
for the rest. Avoid the user API's read endpoints; they expose fields that
the web interface does not need.

## 3. Problem talks

Open <http://127.0.0.1:3000/admin/brokens>. The page lists talks whose
state is `broken` or later in the enum:

- `broken`: review found a problem that needs an administrator.
- `needs_work`: the recording may be recoverable with manual work.
- `lost`: the recording is permanently unusable.
- `ignored`: import-managed state for a talk that disappeared from the
  schedule; restored to `waiting_for_files` if it reappears.
- `uninteresting`: the scheduled item has no useful content.

The table shows the talk ID, title, speakers, track email, the legacy
`comments` column, state, and a **review** link. The review link opens the
normal review page with an administrator warning when the talk is not in
`preview` or `broken`.

The page lists the problem-state talks and links each one to its review page.

!!! bug "The broken-talks view omits trackless talks"

    `/admin/brokens` currently joins the `tracks` table without a left join,
    so a talk without a track is omitted even when its state is `broken` or
    later. Such a talk cannot be opened from that view.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/32)

An empty table is normal when no talk is in one of those states. The
exercise temporarily marks the incomplete second talk as broken so you can
see the view.

### State and progress

The overview's **Edit** dialog can change both `state` and `progress`.
These fields do different things:

- **State** says where the talk is in the pipeline.
- **Progress** says whether the current step is waiting, scheduled,
  running, done, or failed.

`sreview-dispatch` only picks up talks whose progress is `waiting` and
whose state has a matching action. Changing the state alone does not make
the dispatcher act if the progress is still `done` or `running`. This is
a common reason a repaired talk appears stuck; chapter 10 covers recovery
in detail.

For a broken talk, common administrator actions are:

1. Open the review link and inspect the video, comments, and corrections.
2. Use **Complete reset** on the review page to clear the correction values
   and send the talk back to `cutting`.
3. Use **Edit** on `/overview` to set a different state or progress.
4. Add or update an **apology note** in the Edit dialog when the talk is
   usable but has a known problem. It takes effect on the next transcode.
   [Chapter 8](08-transcoding-publishing.md) explains how
   `sreview-transcode` inserts the apology slide after the opening credits
   when `apology_template` is configured.
5. Mark the talk `lost`, `needs_work`, or `uninteresting` when it should not
   be processed. Do not use `ignored` for a talk that remains in the
   schedule; import uses that state for talks that disappear and restores
   them if they return.

Avoid changing a healthy talk's state by hand. The dispatcher and the
review workflow normally own those transitions.

## 4. Editing talks and schedule objects

The overview is the web schedule-management page. An administrator can:

- filter by date, room, track, state, and progress;
- search titles and speakers;
- use **Add Talk** to create a talk in the current event;
- use **Edit** on a row to change an existing talk.

The **Edit** dialog offers:

- title, subtitle, and description;
- speakers, using search to add existing speakers and buttons to remove
  them;
- apology note;
- start and end time;
- track and room;
- state and progress;
- active stream.

**Add Talk** uses the same fields. A title, room, start time, and end time
are required; the slug is generated from the title. The new talk starts in
`waiting_for_files` with progress `waiting`.

The overview manages **talks** only. The other schedule objects are created
by `sreview-import` ([chapter 4](04-import-schedule.md)) or through the REST
API:

| Object | Where it is managed |
|---|---|
| Event | Created by import or `POST /api/v1/event`; the active event is the `event` configuration value. |
| Room | Created by import or `POST /api/v1/room`; its name or altname must match the recording directory used by detection. |
| Track | Created by import or `POST /api/v1/track`; used for filtering, track email, and metadata. |
| Speaker | Created by import or `POST /api/v1/speaker`; the overview can attach existing speakers to a talk, but cannot create new speaker records. |
| Talk | Created by import, the overview, or `POST /api/v1/event/<eventid>/talk`; deleted through the API. |

The overview can display more than one event, but a dispatcher processes
only the event named in its `event` configuration. Another event needs its
own dispatcher configuration. Output paths are derived from each talk's
event, room, and date.

## 5. Corrections, comments, and resets

Open a talk's review page as an administrator and you get the normal review
interface, even when the talk is in `done` or another later state. The page
shows the review videos when they are still available, the previous
comments, and the correction controls. The administrator warning reminds
you that the talk is not in a state where review normally happens.

Corrections are stored per talk and per property. Each submitted round
increases the review serial, and the next preview uses the new serial. The
review page shows the comment log, including comments from earlier rounds.

Three actions are useful during administration:

- **Submit corrections** changes the boundaries, audio channel, or sync and
  sends the talk back through `waiting_for_files` for a re-cut.
- **Complete reset** clears the correction values, keeps the review serial,
  and sets the state to `cutting`. The dispatcher then cuts the talk again
  from the raw files.
- **Other brokenness** marks the talk `broken` and records the reason.

Submitting corrections for a `done` talk is a real change: it sends the
published talk back for review and transcoding. Use it only when the
published video is wrong.

The API exposes the corrections endpoints. The broken-talks table shows the
talk record's `comments` database field; the full comment log is on the
review page.

### Replying to a comment by email

A comment entered on the web page is stored in SReview, but the web interface
does not email it to the speaker. The advanced alternative is
[`sreview-reply`](../reference/cli/sreview-reply.md), which composes and
sends a reply. It addresses the reply to the talk's speaker addresses (plus
the track address), so a speaker with an email address in the schedule is a
recipient; it can also store the reply as a new SReview comment. See the
reference for its invocation, comments, and email requirements.

## 6. Injecting a recording

Injection replaces a talk's source recording with a file uploaded through
the web interface. Use it when the original recording is missing or
unusable, or when a speaker or another reviewer can fix the recording
manually in a way that the review interface cannot: for example, editing out
a long interruption, replacing a broken section, or supplying a complete
corrected file.

The injection URL uses the talk nonce, so you can pass it on to the speaker
or another reviewer:

```text
http://127.0.0.1:3000/i/<nonce>
```

They open the URL, choose a video file, and upload it. The page does not
require an account while the talk is in `preview`.

The intended prerequisites for this hand-off are a talk in `preview` with
`can_inject: true` in its flags. Set the flag before you send the URL. The
overview's Edit dialog does not expose flags, so you cannot set it in the web
interface. Use one of these instead:

- add it to the talk in the schedule and re-import
  ([chapter 4](04-import-schedule.md)):

  ```yaml
  flags:
    can_inject: true
  ```

- patch the talk through `PATCH /api/v1/event/<eventid>/talk/<talkid>`
  with `{"flags":{"can_inject":true}}`;
- merge it into the database directly:

  ```sql
  UPDATE talks
  SET flags = coalesce(flags, '{}'::jsonb) || '{"can_inject": true}'::jsonb
  WHERE id = <talkid>;
  ```

The tutorial schedule already sets `can_inject: true` on **A second talk**.

!!! note "The preview state is the enforced gate"

    In the current implementation, the injection page accepts an upload for
    any talk in `preview` or earlier, even when `can_inject` is not set. The
    flag is what lets the injection page remain available to a
    non-administrator after the talk moves to `injecting`, so the recipient
    can retry. Set it to mark the hand-off, but do not rely on it as the only
    access control.

After an upload, SReview:

1. stores the upload in the collection named by `inject_collection`
   (`input` by default), with an injected stream marker;
2. creates a raw-file record for the talk;
3. sets `active_stream` to the injected stream;
4. moves the talk to `injecting` and queues it for the dispatcher.

The dispatcher then runs the `injecting` action and advances the talk to
`generating_previews`, where the normal preview and review pipeline takes
over.

If the talk has left `preview` and is not in `injecting`, a normal reviewer
cannot use the hand-off; an administrator can still open the page for any
state. Keep the talk in `preview` until the upload succeeds. If it moves to
`injecting`, the `can_inject` flag lets the recipient retry a failed upload.

The relevant options are `inject_collection`, `inject_fatal_checks`, and
`inject_transcode_skip_checks`. The
[`sreview-inject` reference](../reference/cli/sreview-inject.md) documents
them. For an administrator-side CLI injection, see
[Inject an existing prerecording](../how-to/inject-prerecording.md). The lab exercise does not upload a replacement, because it would
replace the synthetic recording that later chapters use.

## 7. Final review and released metadata

A production deployment can add a final human check after the video has
been transcoded, uploaded, and published. The normal chain is:

```text
transcoding -> ... -> publishing -> notify_final -> finalreview
            -> announcing -> ... -> done
```

`notify_final` sends the final-review link. `finalreview` waits for a human.
The reviewer opens `/f/<nonce>`, checks the beginning, end, titles, and
rendering of the published video, and either approves it or requests
unpublishing. Approval marks the final review done, and the dispatcher
advances the talk to `announcing`. A problem moves it to `remove`, where
the configured removal action runs, and then to `removing`, where SReview
waits for the file to disappear.

To make this work, a production deployment needs:

- a `notify_final` action, usually `sreview-notify <talkid> notify_final`;
- `notify_final_actions` and the matching email or command settings;
- `output_video_url_format`, so the final-review page has video URLs;
- `finalhosts`, if the videos are served from another host.

The lab skips `notify_final` and `finalreview` through `state_actions`, so
you will not see the page. The lab also leaves `output_video_url_format`
unset, which would leave the page without video players even if you opened
it as an administrator.

The released metadata endpoint is <http://127.0.0.1:3000/released>. It
returns a JSON catalogue of talks in state `done` for the active event:
conference dates, output video formats, and each talk's title, speakers,
description, start and end times, room, upstream ID, and output path. It is
the endpoint a publishing site can use to list the finished videos. The
workshop talk appears only after it is approved and transcoded.

## Exercise

1. Log in as `dev@dev.dev` with password `dev`.
2. Open `/admin`, `/admin/brokens`, and `/admin/system/` and identify what
   each page is for.
3. If Vera does not exist, create her in `/admin/system/`:
   - email `vera@example.com`;
   - name `Vera Volunteer`;
   - leave **Is administrator** unchecked;
   - check **Is volunteer**;
   - leave **Limited to room** at **All rooms**.
   Copy the generated password from the message. If Vera already exists and
   you do not know her password, reset it from the same page.
4. Before logging out, make sure **A workshop talk** is still in `preview`
   with progress `waiting`; if it is not, edit it in `/overview` and reset
   it. If it already has a reviewer, clear that assignment as described in
   chapter 7. Then log out and log in as Vera. The login opens
   `/volunteer/list`, which claims the workshop talk.
5. Check the assignment:

   ```bash
   docker compose exec db psql -U sreviewuser -d sreviewdb \
     -c "select talks.id, talks.title, talks.state, users.email as reviewer
         from talks left join users on talks.reviewer = users.id
         order by talks.id;"
   ```

   The workshop talk should list `vera@example.com` as its reviewer.
6. Log out, then log back in as the administrator.
7. Open `/overview`, choose **Edit** on **A second talk**, set **State** to
   `broken` and **Progress** to `waiting`, and save. Open `/admin/brokens`
   and confirm that the talk appears with its review link.
8. Return to `/overview`, edit **A second talk** again, set **State** to
   `waiting_for_files` and **Progress** to `running`, and save. Confirm that
   **A second talk** is no longer listed in `/admin/brokens`.
9. Open `/released` and confirm that it lists **A quickstart talk** only.

## Checkpoint

You should be able to show:

- the administrator pages and what each one does;
- Vera as a volunteer account that can log in;
- the workshop talk assigned to Vera in the `reviewer` column;
- the second talk temporarily visible in the broken-talks view;
- the second talk restored to `waiting_for_files` with progress `running`;
- an explanation of the difference between state and progress;
- an explanation of where events, rooms, tracks, speakers, and talks are
  managed;
- an explanation of injection, final review, and the `/released` endpoint.

## If it went wrong

### There is no Admin menu

Log in first. A volunteer account is redirected to `/volunteer/list` and
does not get the administrator menu. Use the administrator account.

### `/admin/system/` returns "Unauthorized (not admin)"

The account is logged in but is not an administrator. Use
`dev@dev.dev`, or give the account the administrator flag.

### Creating a user fails

The email address must be unique. If Vera already exists, use **Reset a
password** instead of creating her again.

### The volunteer list is empty

The list only claims talks in `preview` that have no reviewer. If the
workshop talk was already reviewed, reset it to `preview` with progress
`waiting` through the overview and clear its reviewer assignment. If the
volunteer already holds five assigned talks, the list shows those talks and
claims no new one.

### Selecting a talk on `/admin` reloads the page

The select box on that page is not the current workflow. Use the links on
`/overview` or `/admin/brokens`, or open `/r/<nonce>` directly.

### The broken-talks view is empty

No talk is in `broken`, `needs_work`, `lost`, `ignored`, or
`uninteresting`. The exercise creates one temporarily. If the second talk
does not appear after you mark it broken, check that you saved the overview
dialog and that its state is `broken`.

### A state change does not start any work

The dispatcher only picks up talks with progress `waiting`. Set progress to
`waiting` as well, and check that the dispatcher is running. Chapter 10
covers stuck-state recovery.

### The Edit dialog will not save

The title, room, start time, and end time must be valid. If the **Edit**
button or the dialog stops working after a long session, log in again so
the overview receives a fresh API key cookie.

### The old schedule page does not work

`/admin/schedule/` is legacy. Use `/overview` for talks and the REST API for
events, rooms, tracks, and speakers.

### The final-review page or its videos are missing

The lab intentionally skips final review. A production deployment must
configure `notify_final`, `output_video_url_format`, and the related
notification settings.

## What you learned

- The administrator uses `/overview` for schedule and talk editing,
  `/admin` for a room-grouped list, `/admin/brokens` for problem talks, and
  `/admin/system/` for users.
- Administrators, volunteers, ordinary users, and anonymous reviewers have
  different access.
- User creation generates a password; the room limit affects the admin list
  but not the volunteer claim query.
- State and progress are separate. Recovery usually means setting both the
  state and progress deliberately.
- Talks are managed in the overview; events, rooms, tracks, and speakers
  come from import or the REST API.
- Corrections and comments are visible on the review page; a complete reset
  returns a talk to `cutting`.
- An apology note explains a usable but flawed recording and becomes a slide
  when `apology_template` is configured.
- `sreview-reply` can email a reply to the speaker instead of only storing a
  web comment; see its reference for the advanced workflow.
- The `/i/<nonce>` URL can be passed to a speaker or reviewer for manual
  fixes; set `can_inject` and keep the talk in `preview`.
- Injection replaces a recording and sends the talk back through the media
  pipeline.
- Final review and released metadata are production publishing steps; the
  lab skips final review.
- The `/released` endpoint lists only talks in state `done`.

## Next

The next chapter covers running the system: scheduled detection and import,
the dispatcher, logs and script output, state inspection, stuck-state
recovery, backups, upgrades, and secrets. Keep the lab, Vera's assignment,
and the restored second talk.

For more detail, see the [state machine](../reference/state-machine.md), the
[configuration reference](../reference/configuration/all-options.md), and
the [`sreview-dispatch`](../reference/cli/sreview-dispatch.md),
[`sreview-inject`](../reference/cli/sreview-inject.md), and
[`sreview-notify`](../reference/cli/sreview-notify.md) references.
