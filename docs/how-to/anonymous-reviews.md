# Enable anonymous reviews

**Goal:** expose review links on the overview page without requiring a login.

**Audience:** system administrators.

## When to use this

Use this when reviewers should be able to open talks from `/overview` without
an account, for example for an open review process or a volunteer pool that
does not use SReview logins.

A review link is a bearer capability: anyone who has `/r/<nonce>` can open and
submit a review. `anonreviews` only controls whether those links are exposed
on the overview page to visitors without a session. It does not add a password
or restrict the link to the assigned reviewer.

For the authentication model, see
[Authentication](../reference/web-ui/authentication.md) and
[Security](../reference/operations/security.md).

## Prerequisites

- `sreview-web` running.
- An active event with talks in reviewable states (`preview`, `broken`, or
  `finalreview`).
- Permission to edit `/etc/sreview/config.pm` and restart `sreview-web`.
- TLS on the public site. Review links are secrets; do not send them over
  plain HTTP.

## Steps

### 1. Decide what anonymous access should mean

- `anonreviews = 0`: `/overview` does not expose review links to visitors who
  are not logged in. A review URL that someone already has still works.
- `anonreviews = 1`: the overview API returns a `reviewurl` for talks in
  `preview`, `broken`, or `finalreview`, so an unauthenticated `/overview`
  shows the links.

Set this deliberately. Public review links allow anyone with the URL to submit
a review.

### 2. Set the option

Edit `/etc/sreview/config.pm` and add:

```perl
$anonreviews = 1;
```

Alternatively, `sreview-config` can rewrite the file:

```bash
sudo sreview-config --set=anonreviews=1 --action=update
```

That rewrites the whole file and removes custom comments.

### 3. Restart the web service

```bash
sudo systemctl restart sreview-web
```

Wait until the service is listening again:

```bash
systemctl is-active sreview-web
```

### 4. Verify the overview data

The overview page fetches the event overview API. For the active event:

```bash
eventid=$(sudo -u postgres psql -d sreview -Atc \
  "select id from events where name='testevent';")
curl -s "http://127.0.0.1:8080/api/v1/event/$eventid/overview"
```

With `anonreviews = 1`, a reviewable talk includes a field such as:

```json
"reviewurl": "/r/<nonce>"
```

With `anonreviews = 0`, the same response omits `reviewurl`.

The review page itself remains reachable without a session:

```bash
nonce=$(sudo -u postgres psql -d sreview -Atc \
  "select nonce from talks where id=1;")
curl -s -o /dev/null -w '%{http_code}\n' \
  "http://127.0.0.1:8080/r/$nonce"
```

It should return `200` in both modes.

### 5. Disable anonymous discovery

Set the option back to `0`, or run:

```bash
sudo sreview-config --set=anonreviews=0 --action=update
sudo systemctl restart sreview-web
```

The overview no longer exposes review links. Existing links still work until
the talk nonce is changed or the talk leaves the reviewable states.

## Verify

Check the API in both modes:

```bash
curl -s "http://127.0.0.1:8080/api/v1/event/$eventid/overview" | \
  grep -o '"reviewurl":"[^"]*"' | head
```

With anonymous reviews enabled this prints one or more review URLs; with them
disabled it prints nothing. The `/r/<nonce>` page still returns `200` when a
link is known.

## Roll back

Set `anonreviews` back to `0`, restart `sreview-web`, and confirm that
`reviewurl` is absent from the overview API. If a link has leaked, setting `0`
is not enough: it hides the link but does not revoke it. Rotate the talk nonce
or otherwise invalidate the link; see
[Security](../reference/operations/security.md).

## Notes

- Review links are bearer capabilities. Anyone with the link can review,
  regardless of `anonreviews` and regardless of who is assigned to the talk.
- `anonreviews` affects discovery through `/overview`; it does not protect
  the review URL itself.
- The overview API returns `reviewurl` only for `preview`, `broken`, and
  `finalreview` states. Other states have no review page.
- Use HTTPS for every review link.
- Tested on Debian 13 with SReview 0.11.1-1. With `anonreviews = 0`, the
  overview API omitted `reviewurl`; with `1`, it included
  `"/r/<nonce>"`. The review URL returned HTTP 200 without a session in both
  modes.

## Related

- [Authentication](../reference/web-ui/authentication.md)
- [Routes](../reference/web-ui/routes.md)
- [Reviewing a talk](../reference/web-ui/review-workflow.md)
- [Security](../reference/operations/security.md)
- [Set up volunteer reviewers](volunteer-reviewers.md)
- [Configuration sources and precedence](../reference/configuration/index.md)
