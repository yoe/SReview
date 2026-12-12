# Change the active event

**Goal:** switch the event used by the web interface and dispatcher.

**Audience:** system administrators and event organisers.

## When to use this

Use this between events, when testing another event, or when recovering from
an event configuration mistake. The active event controls which talks the web
overview and dispatcher work with.

Media commands such as `sreview-cut` and `sreview-transcode` operate on a talk
ID, slug, or nonce, not on the active event. Review links remain tied to their
talk nonce.

## Prerequisites

- The target event already exists in the database.
- The event name is known exactly.
- Permission to edit `/etc/sreview/config.pm` and restart services.
- No jobs for the current event that still need the old event selected.

## Steps

### 1. Confirm the event exists

```bash
sudo -u postgres psql -d sreview -c \
  "select id, name from events order by id;"
```

The name must match exactly. Use the `name` column, not the numeric ID.

### 2. Stop the dispatcher and check for running jobs

```bash
sudo systemctl stop sreview-dispatch
```

Check that no talks from the current event are still running or scheduled:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, title, state, progress
   from talks
   join events on events.id = talks.event
   where events.name = 'old-event'
     and progress in ('running', 'scheduled')
   order by id;"
```

Wait for those jobs to finish before switching. Otherwise the dispatcher may
move the talk while you are changing the event.

### 3. Set the event

Edit `/etc/sreview/config.pm`:

```perl
$event = 'new-event';
```

Set it once; do not leave multiple assignments in the file.

!!! warning "Event-specific files are not switched with the event"

    `$event` only selects the event. Credit templates, apology templates,
    output profiles, notification and email templates, and similar settings
    are global configuration, not keyed to the event. If you change them for
    one event, switching back to an earlier event does not restore the old
    values. Change those settings back as well, or the credits, notifications,
    or output will not be what you expect.

### 4. Restart the services

```bash
sudo systemctl restart sreview-web sreview-dispatch
```

The web interface and dispatcher must use the same event name.

## Verify

Check the configured value:

```bash
sreview-config --get=event
```

Check the active event through the web API:

```bash
curl -s http://127.0.0.1:8080/api/v1/config
```

The response contains the active event ID. Confirm it matches the target
event:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, name from events where name = 'new-event';"
```

Open `/overview` and confirm that it lists the new event's talks. Check the
dispatcher log for work on the new event:

```bash
journalctl -u sreview-dispatch --since '5 minutes ago'
```

If the overview is empty, confirm that the event has imported talks and that
the name matches exactly.

## Roll back

Restore the previous `$event` value and restart the services:

```perl
$event = 'old-event';
```

```bash
sudo systemctl restart sreview-web sreview-dispatch
```

Review links and already-created talks remain in the database; switching the
active event does not move or delete them.

## Notes

- `event` is read by `sreview-web` and `sreview-dispatch`. Other components use
  talk IDs or nonces and do not need the same value.
- The name is matched as stored in the `events` table. A typo produces an empty
  overview, not an automatic fallback.
- Do not switch while talks are in `running` or `scheduled`; let those jobs
  finish first.
- Importing a schedule creates or updates events; check the imported event
  name before switching to it.
- Review and final-review links use the talk nonce, so they continue to work
  after the active event changes.
- Tested by creating a second event, switching `$event`, confirming
  `/api/v1/config` returned the new event ID and `/overview` returned 200,
  then restoring the original event.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Import a schedule](import-schedule.md)
- [Manage talk review states](manage-review-states.md)
- [Configuration options](../reference/configuration/all-options.md)
- [State machine](../reference/state-machine.md)
- [`sreview-dispatch`](../reference/cli/sreview-dispatch.md)
