# Security

**Audience:** administrators who deploy SReview where review links, uploaded
media, or administration pages are reachable by other people.

SReview is a review system, not an internet-facing content platform by
default. Its security model relies on a trusted operator, a trusted database,
and treating review links as capabilities.

## Secrets

The configuration can contain several secrets:

| Value | Purpose |
|---|---|
| `secret` | Signs session cookies. Required. |
| `api_key` | Global API key for non-session clients. |
| `adminpw` | Initial administrator password. |
| `dbistring` | May contain a database password. |
| `s3_access_config` | S3 credentials. |
| `sftp_access_config` | SFTP credentials. |
| TLS private keys | Referenced by the reverse proxy, not SReview. |

Protect `/etc/sreview/config.pm` as a secret file. It is Perl code and may be
readable by the `sreview` user, but should not be world-readable.

Rotating `secret` invalidates existing sessions. Rotating `api_key` breaks
integrations that use the global key.

Do not store secrets in command-line arguments, repository files, or
world-readable backups. Encrypt configuration backups.

## Accounts and roles

SReview users have three relevant properties:

- `isadmin`: access to `/admin/system/*` and administrator UI elements.
- `isvolunteer`: redirected to `/volunteer/list` and blocked from `/admin`.
- `room`: limits room-scoped administration where the interface applies it.

Create separate accounts for administrators, volunteers, and integrations.
Do not share the administrator account.

The initial administrator comes from `adminuser` and `adminpw` during database
initialization. Change the password after installation.

## Review links

Review, final-review, and injection links contain a talk nonce. They are
bearer capabilities: anyone who has the link can open the page, and the review
controller does not verify that the visitor is the assigned reviewer.

- Treat review links as secrets unless public anonymous review is intended.
- `anonreviews` exposes review links through `/overview` without login.
- Do not publish review links in public archives or chat logs by accident.
- Inject links allow an upload to replace the recording; protect them
  accordingly.

The nonce is not a substitute for TLS. Use HTTPS for every review link.

## Public endpoints

`/released` is a public JSON catalogue unless the reverse proxy restricts it.
It lists talks in state `done`, their metadata, and relative video paths.

Static intermediate media is served by the web application or a separate
media host. If the directory listing is enabled, anyone can enumerate the
collection. Disable directory indexes unless you intentionally publish the
media tree.

## Uploads

The injection page accepts uploaded media. The application allows requests up
to 2 GiB; the reverse proxy must have a matching or higher limit.

Hardening steps:

- configure `inject_fatal_checks` to reject media that does not meet your
  requirements;
- restrict who can reach injection links;
- enforce storage quotas and monitor free space;
- keep ffmpeg and related media libraries updated, since uploaded files are
  probed and decoded;
- decide whether anonymous injection links are acceptable.

An upload can fill the target collection even when it is rejected later.
Monitor disk usage on the injection collection.

## File permissions

Use a single `sreview` user and group across hosts, or matching numeric
UID/GID.

Recommended practice:

- `config.pm`: readable by root and the `sreview` group only;
- template files: readable by the `sreview` user;
- input collection: read-only for SReview;
- intermediate and output collections: writable only by the `sreview` user
  or group;
- TLS keys: readable only by the proxy user;
- `script_output`: not world-readable, since it can contain commands and
  paths;
- backups: encrypted and access-controlled.

## Database

- Use a dedicated database role with only the privileges SReview needs.
- Prefer a local socket or a private network for the database.
- Use TLS when the database is remote.
- Do not expose PostgreSQL to the public internet.
- Keep `pgcrypto` available for password hashing.
- Back up the database and protect the backup.

The database contains user emails, password hashes, review comments, and
session-related data.

## Network exposure

- Run `sreview-web` on localhost and expose it through a TLS reverse proxy.
- Restrict `/admin` to trusted networks if possible.
- Restrict `/released` if the catalogue should not be public.
- Do not expose the Hypnotoad port, PostgreSQL, S3 credentials, or the
  intermediate collection directly.
- Keep the proxy, application, database, and media libraries patched.

## Content-Security-Policy and headers

The application sets a Content-Security-Policy and the packaged Apache example
sets HSTS, `X-Frame-Options: DENY`, and `X-Content-Type-Options: nosniff`.
Keep those headers unless you have a specific reason to change them.

If videos are served from another host, add it through `vid_prefix` or
`finalhosts` rather than weakening the CSP.

## Secrets in job environments

Scheduler and container integrations can expose configuration to jobs:

- `state_actions` commands are rendered and may appear in logs;
- `script_output` files can contain paths and command output;
- the Kubernetes `run-kube` helper exports every non-default configuration
  value into the job environment.

Keep unrelated secrets out of the shared configuration, or supply them through
the integration's secret mechanism instead of ordinary configuration values.

## Hardening checklist

- [ ] `secret` is strong and not the packaged default.
- [ ] `api_key` is strong, or unset if unused.
- [ ] The initial administrator password has been changed.
- [ ] `/etc/sreview/config.pm` is not world-readable.
- [ ] Review and injection links are treated as secrets.
- [ ] `anonreviews` matches the intended policy.
- [ ] `/released` and `/admin` exposure matches the intended policy.
- [ ] Directory indexes are disabled unless intentional.
- [ ] Injection uploads have checks and storage limits.
- [ ] The reverse proxy enforces TLS and request-size limits.
- [ ] PostgreSQL is not publicly reachable.
- [ ] Collections have least-privilege permissions.
- [ ] Backups are encrypted and access-controlled.
- [ ] Scheduler job environments do not leak unrelated secrets.

## Common failures

- **Everyone can read the configuration.** Fix ownership and mode; rotate
  exposed secrets.
- **A review link leaked.** Treat the talk as exposed; review the comments and
  corrections, and rotate links by changing the talk nonce if your workflow
  supports it.
- **The media directory can be listed.** Disable autoindex in the proxy or web
  server.
- **An upload filled the disk.** Enforce quotas, monitor the injection
  collection, and limit upload size at the proxy.
- **The API key appears in logs.** Send it in the `X-SReview-Key` header, not
  in URLs, and scrub logs.
- **The database is reachable remotely.** Restrict it with firewall rules and
  PostgreSQL `listen_addresses`.
- **A scheduler job exposes configuration.** Move secrets to the scheduler's
  secret mechanism instead of ordinary configuration.
- **TLS terminates but review links use HTTP.** Generate links with the
  public HTTPS base URL and redirect HTTP to HTTPS.

## See also

- [Rotate secrets and API keys](../../how-to/rotate-secrets.md)
- [Authentication](../web-ui/authentication.md)
- [Reverse proxy](../deployment/reverse-proxy.md)
- [Storage layouts](../deployment/storage-layouts.md)
- [Backup and restore](backup-restore.md)
- [Configuration options](../configuration/all-options.md)
