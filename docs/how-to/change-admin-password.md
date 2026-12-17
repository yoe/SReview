# Change an administrator password

**Goal:** set a new password for an SReview administrator or reset a locked-out
account.

**Audience:** system administrators.

## When to use this

Use this when an administrator leaves, a password is exposed, or nobody can log
in to `/admin/system`. The `adminpw` configuration value only seeds the initial
administrator during database initialization; changing it later does not change
an existing account.

## Prerequisites

- Administrator access to the web interface, or database access for recovery.
- `pwgen` installed on the host for the web reset and `sreview-user` actions.
- HTTPS access to the login page.
- Permission to edit the database or run `sreview-user`.

## Steps

### 1. Change your own password in the web interface

Log in as an administrator, open `/admin/system`, and use **Change my
password**. Enter the new password twice and submit.

The route updates `users.password` using PostgreSQL's bcrypt `crypt` function.
Existing sessions stay valid; rotating the cookie `secret` is what logs users
out.

### 2. Reset another user's password in the web interface

On `/admin/system`, use **Reset a password** and enter the user's email. SReview
generates a ten-character password with `pwgen`, stores its hash, and shows the
generated password once in the flash message.

If `pwgen` is missing, install it before using this form:

```bash
sudo apt install pwgen
```

### 3. Reset a password with sreview-user

The command-line equivalent is:

```bash
sudo -u sreview sreview-user \
  -u admin@example.org \
  -a pwreset
```

It prints:

```text
New password is <generated-password>
```

Capture that output securely and give the password to the user; it is not
stored in plaintext. `sreview-user` also supports `-a create` and `-a delete`.
Use `-d` with `create` to make the new user an administrator.

### 4. Recover access with SQL

If no administrator can log in, set a known temporary password directly:

```sql
UPDATE users
SET password = crypt('temporary-password', gen_salt('bf', 8))
WHERE email = 'admin@example.org';
```

Then log in and change it to a permanent value. Do not store the temporary
password in shell history or a world-readable file.

### 5. Verify

Log out and back in with the new password. The login form posts to
`/login_post` with `email` and `pass`.

A successful login redirects (HTTP 302). A wrong password renders the login
error page instead.

With database access, confirm the hash matches:

```sql
SELECT email, isadmin,
       password = crypt('temporary-password', password) AS matches
FROM users
WHERE email = 'admin@example.org';
```

## Roll back

Set the previous password again with the web form, `sreview-user -a pwreset`,
or the SQL update. Passwords are hashed, so you cannot recover the old value
from the database; restore a database backup only if you need the exact prior
hash.

## Notes

- `adminpw` is used only when the database is initialized. It does not update an
  existing user.
- Passwords are stored as bcrypt hashes using PostgreSQL's `crypt` and
  `gen_salt('bf', 8)`.
- Resetting a password does not change `isadmin`, `isvolunteer`, or room
  assignments.
- Existing sessions continue until they expire or the cookie `secret` is
  rotated. See [Rotate secrets and API keys](rotate-secrets.md).
- The web reset and `sreview-user -a pwreset` display the generated password in
  plaintext once. Handle that output as a secret.
- Tested by creating temporary administrators with `sreview-user`, resetting a
  password with `sreview-user -a pwreset`, updating one through SQL, and
  verifying successful and failed web logins. The temporary users were deleted.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Security](../reference/operations/security.md)
- [Authentication](../reference/web-ui/authentication.md)
- [Rotate secrets and API keys](rotate-secrets.md)
- [`sreview-user`](../reference/cli/sreview-user.md)
- [Tutorial chapter 9: Administration](../tutorial/09-administration.md)
