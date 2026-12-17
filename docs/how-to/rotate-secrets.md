# Rotate secrets and API keys

**Goal:** replace SReview's session secret and API key, and update the clients
that use them.

**Audience:** system administrators.

## When to use this

Use this after a suspected leak, when an administrator or integration leaves,
or on a regular security schedule. The cookie secret and API key are separate
values with different effects:

- rotating `secret` invalidates existing web sessions;
- rotating `api_key` breaks every integration that uses the global API key.

For the full list of configuration secrets, see
[Security](../reference/operations/security.md#secrets).

## Prerequisites

- Read and write access to `/etc/sreview/config.pm`.
- Permission to restart `sreview-web` and any other service that reads the
  configuration.
- A list of API clients, scripts, and integrations that use `api_key`.
- A way to distribute the new key to those clients before the old one is
  revoked.
- A temporary rollback copy of the configuration.

## Steps

### 1. Back up the current configuration

```bash
sudo cp /etc/sreview/config.pm /etc/sreview/config.pm.before-rotation
```

This is a temporary rollback copy. Keep it until the new secrets have been
verified and you have decided to stay with them, then delete it.

### 2. Generate new values

Generate a new cookie secret:

```bash
openssl rand -base64 32
```

Generate a new API key, or use your password manager's generator:

```bash
openssl rand -base64 32
```

Use independent values for `secret` and `api_key`.

Base64 values can contain `+`, `/`, and `=`. Keep them in single quotes in
the Perl configuration.

### 3. Update the configuration

Edit `/etc/sreview/config.pm`:

```perl
$secret = 'NEW_COOKIE_SECRET';
$api_key = 'NEW_API_KEY';
```

### 4. Restart the web service

```bash
sudo systemctl restart sreview-web
```

Hypnotoad can take a short time to stop its workers and start listening again.
Check that it is actually listening before testing clients:

```bash
systemctl is-active sreview-web
```

If another service reads `secret` or reads configuration at startup, restart
it too.

### 5. Update API clients

Every client that sends the global API key must use the new value in its
`X-SReview-Key` header. Deploy the new key to clients before revoking the old
one; this is a breaking change for any client still using the old key.

Test the new key against an endpoint that requires it:

```bash
curl -s -o /dev/null -w '%{http_code}\n' \
  -X POST \
  -H 'Content-Type: application/json' \
  -H 'X-SReview-Key: NEW_API_KEY' \
  -d '{"name":"key-test"}' \
  http://127.0.0.1:8080/api/v1/event
```

A successful request returns HTTP 200. Do not keep the test event; remove it
through the API or the database after verification.

### 6. Rotate other credentials separately

`secret` and `api_key` are only two of the secrets in the configuration. For
each of these, create the new credential at the provider first, update the
configuration, verify access, then revoke the old credential:

- the PostgreSQL role password in `dbistring`;
- `s3_access_config` access keys;
- `sftp_access_config` credentials;
- TLS private keys used by the reverse proxy;
- the initial administrator password, if it is still in use.

Do not rotate all independent credentials at once unless you can roll back
each one.

## Verify

Check the configuration values without printing them into shell history:

```bash
sreview-config --get=secret >/dev/null && echo secret-present
sreview-config --get=api_key >/dev/null && echo api-key-present
```

Test API authentication with the old and new keys:

```bash
curl -s -o /dev/null -w 'old=%{http_code}\n' \
  -X POST -H 'Content-Type: application/json' \
  -H 'X-SReview-Key: OLD_API_KEY' \
  -d '{"name":"key-test-old"}' \
  http://127.0.0.1:8080/api/v1/event

curl -s -o /dev/null -w 'new=%{http_code}\n' \
  -X POST -H 'Content-Type: application/json' \
  -H 'X-SReview-Key: NEW_API_KEY' \
  -d '{"name":"key-test-new"}' \
  http://127.0.0.1:8080/api/v1/event
```

The old key should return 401 and the new key should return 200. Remove the
test events afterward.

Open the web interface and log in again. Rotating `secret` invalidates
existing session cookies, so every user must authenticate again.

Once everything works and you intend to keep the new secrets, delete the
rollback copy:

```bash
sudo rm /etc/sreview/config.pm.before-rotation
```

That leaves only the active configuration file.

## Roll back

Restore the rollback copy and restart the web service:

```bash
sudo cp /etc/sreview/config.pm.before-rotation /etc/sreview/config.pm
sudo systemctl restart sreview-web
```

This restores the old session secret and API key. It does not restore a
credential that was already revoked at an external provider; create a new one
if the old value can no longer be used.

## Notes

- `secret` signs session cookies. Changing it logs every user out.
- `api_key` is a single global key. There is no per-client key or scope; all
  API integrations share it.
- Update API clients before removing the old key, or their requests start
  returning 401.
- Rotating database, S3, SFTP, and TLS credentials can require coordinated
  changes on external systems. Do them one at a time.
- Store the configuration and its backups as secrets. Do not commit them or
  place them in world-readable directories. Keep the rollback copy only until
  the rotation is verified, then delete it so the old secrets are not
  retained.
- The test rotated `api_key`: the old key returned 401 and the new key created
  a test event successfully. The cookie-secret rotation was applied and the
  web service restarted, but existing browser sessions were not exercised.
- Tested on Debian 13 with SReview 0.12.0-1.

## Related

- [Security](../reference/operations/security.md)
- [Configuration options](../reference/configuration/all-options.md)
- [Put SReview behind a TLS reverse proxy](tls-reverse-proxy.md)
- [Back up and restore SReview data](backup.md)
- [Enable and authenticate to the REST API](../developer/rest-api.md)
