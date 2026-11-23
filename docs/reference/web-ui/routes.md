# Web routes

**Audience:** administrators and integrators who need to know which URLs the
SReview web application serves.

The web application is a Mojolicious application. Routes fall into four
groups: public pages, review and injection pages, logged-in volunteer pages,
and administration pages.

## Public routes

These routes do not require a session:

| Method | Route | Purpose |
|---|---|---|
| `GET` | `/` | Landing page. |
| `GET` | `/login` | Login form. |
| `POST` | `/login_post` | Authenticate and start a session. |
| `GET` | `/overview` | Talk overview. |
| `GET` | `/released` | Public JSON catalogue; see [released metadata](released-metadata.md). |
| `GET` | `/i/:nonce` | Injection page for a talk nonce. |
| `POST` | `/i/:nonce/update` | Upload or replace an injected recording. |
| `GET` | `/r/:nonce` | Review page for a talk nonce. |
| `POST` | `/r/:nonce/update` | Submit a review decision or corrections. |
| `GET` | `/r/:nonce/data` | Preview data used by the review page. |
| `GET` | `/f/:nonce` | Final-review page for a talk nonce. |
| `POST` | `/f/:nonce/update` | Submit a final-review decision. |

## Session routes

`POST /login_post` checks the credentials against the `users` table and stores
the user ID, email, administrator flag, volunteer flag, name, and room in the
session.

- Volunteers are redirected to `/volunteer/list`.
- Non-volunteer administrators are redirected to `/overview` and receive an
  API-key cookie.
- Other non-volunteer users are redirected to `/overview` without an API key.

!!! bug "API key access is not restricted to administrators"

    `POST /login_post` currently issues a session API key to every
    non-volunteer account, and the API accepts any valid session key without
    an administrator check. Only administrator accounts should receive a
    session key and use API-key-protected operations.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/27)

`/admin/logout` clears the session and the API-key cookie.

## Volunteer routes

The `/volunteer` prefix requires a session:

| Method | Route | Purpose |
|---|---|---|
| `GET` | `/volunteer/list` | List and claim talks for review. |
| `POST` | `/volunteer/skip/:talk` | Assign a claimed talk to `volunteer_skip_user`. |

## Administration routes

The `/admin` prefix requires a session and redirects volunteers to
`/volunteer/list`. It is available to logged-in non-volunteer users; the
system pages additionally require the administrator flag.

| Method | Route | Purpose |
|---|---|---|
| `GET` | `/admin/` | Administrative dashboard. |
| `ANY` | `/admin/schedule/` | Schedule overview. |
| `ANY` | `/admin/schedule/list` | Schedule talk list. |
| `ANY` | `/admin/schedule/talk/` | Edit a scheduled talk. |
| `GET` | `/admin/brokens` | Table of broken and later-state talks. |
| `GET` | `/admin/logout` | Clear the session. |

### System routes

The `/admin/system` prefix requires the administrator flag:

| Method | Route | Purpose |
|---|---|---|
| `GET` | `/admin/system/` | System dashboard and user list. |
| `GET` | `/admin/system/adduser` | Create a user with a generated password. |
| `GET` | `/admin/system/chpw` | Reset another user's password. |
| `GET` | `/admin/system/setpw` | Change the current user's password. |

The user-management routes generate passwords with `pwgen` and store them
with PostgreSQL `crypt()`.

## Fallback

Any other path is handled by:

```text
GET *any -> redirect to /overview
```

A mistyped or removed route therefore lands on the overview page rather than
returning 404.

## Configuration

| Option | Effect |
|---|---|
| `dbistring` | Database connection for users and talks. |
| `event` | Event served by the application. |
| `secret` | Session signing secret; the application refuses to start with the insecure default. |
| `pubdir`, `vid_prefix` | Static intermediate files and the URL prefix under which they are served. |
| `finalhosts` | Additional hosts allowed in the final-review page's `media-src` CSP directive. |
| `web_pid_file` | PID file when running under Hypnotoad. |
| `s3_access_config`, `accessmethods` | Collections used by the web application. |

## Common failures

- **A page redirects to `/login`.** The route requires a session.
- **A volunteer is redirected to `/volunteer/list`.** Volunteer sessions
  cannot use `/admin`.
- **A system page returns 403.** The user is logged in but does not have the
  administrator flag.
- **A URL lands on `/overview` instead of a 404.** The fallback route catches
  unknown paths.
- **The review video does not load.** Check `pubdir`, `vid_prefix`, and the
  web server configuration for the intermediate collection.
- **The final-review video does not load.** Check `finalhosts` and the
  `media-src` CSP directive.

## See also

- [Web application internals](../../developer/web-application.md)
- [Released metadata](released-metadata.md)
- [State machine](../state-machine.md)
- [Files and collections](../files/index.md)
- [Configuration options](../configuration/all-options.md)
- [Tutorial chapter 9: Administration](../../tutorial/09-administration.md)
