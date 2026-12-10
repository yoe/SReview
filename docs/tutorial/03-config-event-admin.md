# 3. Create an event, room, and admin user

**Goal:** understand the core database objects and create the event, room,
speaker, talk, and administrator that the rest of the tutorial uses.

The sample schedule is the supported way to create the event and room. This
chapter imports it once and then creates the users who work with it. Chapter
4 explains the schedule format and its other parsers in more detail.

## The core objects

| Object | Table | What it means |
|---|---|---|
| **Event** | `events` | The conference or event. The configuration's `event` value selects the active event for the web interface and dispatcher. |
| **Room** | `rooms` | A physical room. Its name must match the room component parsed from recording filenames. |
| **Track** | `tracks` | An optional grouping. A track can carry an email address for track notifications; it is independent of the room. |
| **Speaker** | `speakers` | A person attached to talks. Speakers have email addresses for notifications, but a speaker is not automatically a login user. |
| **Talk** | `talks` | A scheduled item with a title, room, event, optional track, start and end time, state, and slug. |
| **User** | `users` | A login account. It can be an administrator, a volunteer, or an ordinary user, and can be limited to a room. |

Talks and speakers are linked through `speakers_talks`. The `talk_list`
view joins the event, room, track, speaker, and state information that the
overview uses.

## 1. Start with the lab running

If the lab from chapter 2 is not running, start it and wait for the web
interface to return `200`:

```bash
docker compose up -d
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/
```

The sample schedule is the same one the [quickstart](../quickstart/docker.md)
uses: event `testevent`, room `main`, speaker **Sammy Speaker**, and one
talk, **A quickstart talk**. It has no track; tracks are optional.

## 2. Create the event and room by importing the sample

```bash
docker compose exec worker sreview-import
```

The command has no normal output. It creates the event, room, speaker, and
talk from the sample schedule. Importing the same schedule again updates
the existing objects rather than duplicating them; chapter 4 covers
idempotency and the other schedule formats.

Inspect the objects:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name from events;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name, altname, outputname from rooms;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name, email from speakers;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, name, email from tracks;"
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks;"
```

Expected results:

- one event, `testevent`;
- one room, `main`, with `altname` and `outputname` also set to `main`;
- one speaker, `Sammy Speaker`, with `sammy@example.com`;
- no tracks;
- one talk, **A quickstart talk**, in state `waiting_for_files` with
  progress `waiting`.

The `talk_list` view shows the joined result the web interface uses:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select name, event, room, state from talk_list;"
```

Expected:

```text
       name        |   event   | room |       state
-------------------+-----------+------+-------------------
 A quickstart talk | testevent | main | waiting_for_files
(1 row)
```

The talk is waiting because the recording has not been detected yet.
Chapter 5 connects the recording to this talk.

## 3. Confirm the active event

The web interface and dispatcher filter their work by the configured event
name:

```bash
docker compose exec worker sreview-config --get=event
```

Expected:

```text
"testevent"
```

This matches the imported event. If you import a differently named event,
change the active event through the configuration methods from
[chapter 2](02-lab-setup.md) (the `SREVIEW_EVENT` environment value or the
image configuration) and restart the web container. Otherwise the web
interface cannot find the event and the dispatcher ignores its talks.

## 4. Create an administrator

The development administrator `dev@dev.dev` already exists. Create another
administrator for Otto, the event organiser:

```bash
docker compose exec worker sreview-user -u otto@example.com -a create -d
```

The command prints a generated password:

```text
New password is <generated-password>
```

Record the password. The `-d` flag makes the account an administrator. The
`dev@dev.dev` account remains available.

Check the users:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select email, isadmin, isvolunteer, room from users order by id;"
```

Expected:

```text
      email       | isadmin | isvolunteer | room
------------------+---------+-------------+------
 dev@dev.dev      | t       | f           |
 otto@example.com | t       | f           |
(2 rows)
```

Log in as Otto at <http://127.0.0.1:3000/>. The login redirects to the
overview at <http://127.0.0.1:3000/overview>. The overview is the schedule
management page and lists the imported talk for the active event.

The older `/admin/` pages still exist and will be replaced eventually.
They are not needed for the schedule workflow described here; the overview
is the schedule management page.

## Importing versus editing talks

The sample used `sreview-import`. A logged-in administrator can also list,
create, update, and delete talks through the schedule management page at
`/overview`. The event and room still need to exist; the schedule interface
manages talks within the active event and its existing rooms.

There is a trade-off:

- **Using `sreview-import`** means no per-talk edits in the SReview web
  interface, but it requires a machine-parseable schedule. If the
  conference management system can export YAML, XML, or another supported
  format at the click of a button, this is little work. If it cannot, the
  export may be a lot of work to create.
- **Using the web schedule management** avoids hand-writing YAML or XML
  and is easier than authoring a schedule file, but the administrator does
  more work per talk. For a small event, that may be the right choice.

This tutorial continues with `sreview-import` because the sample schedule
already exists and the import path is reproducible. A small event without a
machine-readable schedule can create its talks through the web interface
instead.

## 5. Create a volunteer (optional)

Volunteers are users with `isvolunteer` set. The user management form
creates them; the `sreview-user` command creates administrators or ordinary
users but not volunteers.

The user management form is on one of the older `/admin/` pages. It has no
replacement elsewhere yet, so use it only for this step.

1. Log in as an administrator.
2. Open <http://127.0.0.1:3000/admin/system/>.
3. Use **Create a new user**:
   - email `vera@example.com`;
   - name `Vera Volunteer`;
   - check **Is volunteer**;
   - choose a room or leave **All rooms**.
4. Submit the form. The page shows the generated password in a flash
   message. Record it.

Log in as Vera. The login redirects to `/volunteer/list`, not the overview;
volunteer accounts are kept in the volunteer workflow.

If the password is lost, reset it from the worker:

```bash
docker compose exec worker sreview-user -u vera@example.com -a pwreset
```

The command prints a new password. Check the user flags:

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select email, isadmin, isvolunteer, room from users order by id;"
```

Vera has `isadmin = f` and `isvolunteer = t`.

## Administrators, volunteers, and anonymous reviewers

- **Administrator** (`isadmin`): can review any talk and manage users.
  Created with `sreview-user -d` or the user management form.
- **Volunteer** (`isvolunteer`): can review a set of talks assigned to them
  by the system. Created through the same user management form.
- **Ordinary user**: a login without either flag. Such a user can open
  review links and work with talks they are entitled to see.
- **Anonymous reviewer**: no login at all. Review URLs use a talk nonce, and
  the `anonreviews` configuration value controls whether the overview and
  review links are discoverable without credentials. The review URL itself
  does not require authentication. See
  [Enable anonymous reviews](../how-to/anonymous-reviews.md).

A speaker is not automatically a user. The speaker record carries the
email address used for notifications; a login account is a separate object.
The [quickstart's configuration
section](../quickstart/docker.md) covers `anonreviews`, and chapter 7 walks
through the review workflow.

## Exercise

1. Import the sample schedule if you have not done so.
2. Confirm that the event, room, speaker, and talk exist and that `tracks`
   is empty.
3. Create Otto's administrator account and log in.
4. Open `/overview` and find **A quickstart talk**.
5. Confirm that the active event is `testevent`.
6. Optionally create Vera's volunteer account and confirm that her login
   lands on `/volunteer/list`.
7. Open `/overview` and note the talk management controls. Do not change
   the sample talk yet.

## Checkpoint

You should be able to show:

- event `testevent`, room `main`, speaker **Sammy Speaker**, and talk
  **A quickstart talk**;
- no tracks, which is expected for the sample;
- talk state `waiting_for_files` and progress `waiting`;
- `sreview-config --get=event` returning `"testevent"`;
- Otto's account in `users` with `isadmin = t`;
- optionally Vera's account with `isvolunteer = t`;
- the talk visible in the overview.

## If it went wrong

### The import reports a missing database schema

The web container has not finished initializing the database. Wait for the
`200` response from the web interface, then rerun the import. Chapter 2
covers the startup check.

### The event does not appear in the web interface

The configured event and the imported event names must match. Check
`sreview-config --get=event` and `select name from events;`. If they differ,
change the active event configuration and restart the web container.

### The administrator email already exists

Use a different email address, or reset the existing account instead:

```bash
docker compose exec worker sreview-user -u otto@example.com -a pwreset
```

### The login fails

Use the generated password printed by `sreview-user`, or reset it with
`-a pwreset`. The administrator form's generated password is shown only in
the flash message after creation.

### The volunteer login goes somewhere unexpected

A volunteer account redirects to `/volunteer/list`; this is expected.
Non-volunteer accounts use the overview.

### `tracks` is empty

The sample schedule has no track. That is expected; chapter 4 covers
schedule fields, including tracks.

## What you learned

- An event owns rooms, talks, speakers, and optional tracks; the configured
  `event` selects the active one.
- `sreview-import` creates the event, room, speaker, and talk from a
  schedule.
- Speakers and login users are separate objects.
- Administrators, volunteers, and ordinary users have different entry
  points; anonymous reviewers use review links.
- Talks can come from an imported schedule or from the web schedule
  management; the choice is a trade-off between maintaining a
  machine-parseable schedule and doing each talk manually.
- The talk appears in the overview because it belongs to the active event.

## Next

[Chapter 4: Import a schedule](04-import-schedule.md) covers schedule
formats, fields, stable IDs, idempotency, and the second room and extra
talks used by the later chapters. The [Docker
quickstart](../quickstart/docker.md) shows the same import step if you want
to run it outside the tutorial.

Keep the lab and the users you created for the next chapter.
