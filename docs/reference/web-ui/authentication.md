# Authentication

**Audience:** administrators who manage accounts and integrators who call the
API.

The web application has two authentication mechanisms:

- browser sessions, created by the login form;
- API keys, supplied in the `X-SReview-Key` header.

Some pages are public and need neither.

## Browser login

`POST /login_post` checks the submitted email and password against the
`users` table:

```sql
SELECT id, isadmin, isvolunteer, name, room
FROM users
WHERE email = ? AND password = crypt(?, password)
```

On success it stores the user ID, email, administrator flag, volunteer flag,
name, and room in the session.

- Volunteers are redirected to `/volunteer/list`.
- Non-volunteer administrators are redirected to `/overview` and receive a
  `sreview_api_key` cookie containing a generated API key.
- Other non-volunteer users are redirected to `/overview` without an API key.

On failure, the login page reports an incorrect username or password.

## Session secret

The application refuses to start while `secret` is still the insecure default
value `_INSECURE_DEFAULT_REPLACE_ME_`. Set a strong value before exposing the
application.

## User flags

| Flag | Effect |
|---|---|
| `isadmin` | Grants access to `/admin/system/*` and marks the session as administrator for administrator-specific interface elements. |
| `isvolunteer` | Redirects the user to `/volunteer/list` and prevents access to `/admin`. |
| `room` | Limits the user to talks in that room where the administration interface applies room filtering. |

## User management

Administrators create and manage accounts under `/admin/system/`:

| Route | Purpose |
|---|---|
| `/admin/system/` | User list and dashboard. |
| `/admin/system/adduser` | Create a user with a generated password. |
| `/admin/system/chpw` | Reset another user's password. |
| `/admin/system/setpw` | Change the current user's password. |

New and reset passwords are generated with `pwgen` and stored as PostgreSQL
`crypt()` hashes with a bcrypt salt:

```sql
crypt(password, gen_salt('bf', 8))
```

Copy the generated password from the confirmation message and pass it to the
user through a secure channel. There is no self-service password reset.

The `adminuser` configuration creates the initial administrator when the
database is initialized.

## API keys

API operations use the `X-SReview-Key` header. The API accepts two key types:

1. If the browser session contains an API key, the header must match that
   session key. This key is also stored in the `sreview_api_key` cookie.
2. Otherwise, the header is compared with the global `api_key`
   configuration value.

If neither is configured, the API reports that the key is not configured.

The session key is regenerated at login. The global `api_key` is intended for
non-interactive integrations.

Only administrator accounts receive a session API key. A non-administrator
login is authenticated for the web interface but does not receive a key that
can call the API. All API operations that require an API key require an
administrator key; see the
[REST API authentication](../../developer/rest-api.md#authentication).

!!! bug "API key access is not restricted to administrators"

    `POST /login_post` currently issues a session API key to every
    non-volunteer account, and the API accepts any valid session key without
    an administrator check. Only administrator accounts should receive a
    session key and use API-key-protected operations.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/27)

## Public access

These routes do not require a session:

- `/`, `/login`, and `/login_post`;
- `/overview` and `/released`;
- the review, final-review, and injection links;
- static files served from the intermediate collection.

A review link is a bearer capability: anyone who has it can open the page.
Posting review links publicly can be intentional, especially when
`anonreviews` is set; otherwise, treat the link as a secret. The review
controller does not verify that the visitor is the assigned reviewer.

`anonreviews` controls whether `/overview` exposes review links to visitors
who are not logged in. Review links themselves are always anonymous.

## Configuration

| Option | Effect |
|---|---|
| `secret` | Session signing secret. Required; the insecure default is rejected. |
| `api_key` | Global API key for non-session API clients. |
| `adminuser` | Email address for the initial administrator. |
| `adminpw` | Initial password for `adminuser`. Both values are required to create the account at database initialization. |
| `dbistring` | Database connection for users and sessions. |
| `anonreviews` | Exposes review links through `/overview` without requiring login. |

## Common failures

- **The application refuses to start.** `secret` is still the insecure
  default.
- **Login fails.** Check the email, password, and the `users` row.
- **A user is redirected to the volunteer list.** The `isvolunteer` flag is
  set.
- **A system page returns 403.** The user is missing the `isadmin` flag.
- **The API reports “key not configured”.** Set `api_key`, or log in as an
  administrator to get a session key.
- **The API reports “key invalid”.** The `X-SReview-Key` header does not
  match the session key or the global `api_key`.
- **A review link works for anyone.** That is working as designed; treat the
  link as a secret unless public anonymous review is intended.
- **A generated password is lost.** Reset it through `/admin/system/chpw`.

## See also

- [Web application internals](../../developer/web-application.md)
- [REST API usage](../../developer/rest-api-usage.md)
- [Web routes](routes.md)
- [Enable anonymous reviews](../../how-to/anonymous-reviews.md)
- [Volunteer workflow](volunteer-workflow.md)
- [Reviewing a talk](review-workflow.md)
- [Configuration options](../configuration/all-options.md)
- [Tutorial chapter 9: Administration](../../tutorial/09-administration.md)
