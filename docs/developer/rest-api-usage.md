# REST API usage

**Audience:** integrators who create or query SReview data over HTTP.

The generated [REST API reference](rest-api.md) lists every documented
operation, its request schema, and whether its controller exists in this
checkout. This page covers the common authentication and workflow patterns.
Use the generated reference for the complete operation list.

## Base URL

The API is mounted under:

```text
/api/v1
```

For example:

```bash
API=https://review.example.org/api/v1
```

All request and response bodies are JSON unless an operation says otherwise.

## Authentication

Most write operations require an API key in the `X-SReview-Key` header:

```bash
KEY='your-api-key'
curl -fsS \
  -H "X-SReview-Key: $KEY" \
  "$API/event/list"
```

The key comes from one of two places:

- the global `api_key` configuration value, for non-interactive clients;
- the `sreview_api_key` cookie created by an administrator browser login.

The browser sends its session key in the same header. A session key does not
authorize a request without the header. If `api_key` is not configured and
there is no session key, authenticated operations return `401`.

!!! bug "API key access is not restricted to administrators"

    `POST /login_post` currently issues a session API key to every
    non-volunteer account, and the API accepts any valid session key without
    an administrator check. Only administrator accounts should receive a
    session key and use API-key-protected operations.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/27)

Read-only operations may be public; the generated reference shows the
security requirement for each operation. OAuth2 is not implemented.

## Request conventions

- Use `Content-Type: application/json` for request bodies.
- IDs in paths are numeric database IDs, not slugs or names.
- Talk operations are nested under an event:
  `/event/{eventId}/talk/{talkId}`.
- Timestamps use ISO 8601. Include an explicit offset, for example
  `2026-05-01T10:00:00+02:00`.
- A talk created without a slug gets one generated from its title.

## Read events and talks

List events:

```bash
curl -fsS "$API/event/list"
```

Get one event:

```bash
curl -fsS "$API/event/1"
```

List talks in an event:

```bash
curl -fsS "$API/event/1/talk/list"
```

List talks in a specific state:

```bash
curl -fsS "$API/event/1/talk/bystate/waiting_for_files"
```

Get one talk:

```bash
curl -fsS "$API/event/1/talk/42"
```

The configured active event is available from:

```bash
curl -fsS "$API/config"
```

## Create an event and its objects

Create an event:

```bash
curl -fsS -X POST \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{"name":"ExampleConf 2026"}' \
  "$API/event"
```

Save the returned `id` as `EVENT`.

Create a room:

```bash
curl -fsS -X POST \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{"name":"Main","outputname":"main"}' \
  "$API/room"
```

Create a track:

```bash
curl -fsS -X POST \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{"name":"Plenary","email":"plenary@example.org","upstreamid":"plenary"}' \
  "$API/track"
```

Create a speaker:

```bash
curl -fsS -X POST \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{"name":"Sammy Speaker","email":"sammy@example.org","upstreamid":"sammy"}' \
  "$API/speaker"
```

Create a talk in the event. `room` and `track` are the IDs returned above:

```bash
curl -fsS -X POST \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{
    "title": "Opening talk",
    "room": 1,
    "track": 1,
    "starttime": "2026-05-01T10:00:00+02:00",
    "endtime": "2026-05-01T10:30:00+02:00",
    "upstreamid": "talk-1"
  }' \
  "$API/event/$EVENT/talk"
```

Link speakers to the talk:

```bash
curl -fsS -X PUT \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '[1]' \
  "$API/event/$EVENT/talk/$TALK/speakers"
```

The list contains speaker IDs returned by the speaker creation call.

## Create and update users

User accounts are managed through `POST /user` and `PATCH /user/{userId}`.
The `User` schema names the room restriction `limitToRoom`; the value is the
numeric ID of a room. To create a user limited to the main room:

```bash
curl -fsS -X POST \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{
    "name": "Example User",
    "email": "user@example.org",
    "limitToRoom": 1
  }' \
  "$API/user"
```

Use `PATCH /user/<id>` with `{"limitToRoom":2}` to change the restriction.
The API field maps to the `users.room` column; omitting it leaves the
restriction unset. The [user endpoint reference](rest-api.md#user) notes a
current restriction on this field.

!!! bug "`limitToRoom` is passed to SQL unchanged"

    `POST /user` and `PATCH /user/{userId}` currently pass OpenAPI field
    names directly to SQL. Because the database column is `room`, not
    `limitToRoom`, a request containing `limitToRoom` tries to write a
    non-existent column and fails before the user is created or updated.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/26)

## Update a talk

Use `PATCH` with the fields to change:

```bash
curl -fsS -X PATCH \
  -H "X-SReview-Key: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{"title":"Opening talk (updated)"}' \
  "$API/event/$EVENT/talk/$TALK"
```

The response is the updated talk object.

## Errors and limitations

- Authentication failures return `401`; check `api_key`, the session key, and
  the `X-SReview-Key` header.
- Validation errors return an `errors` array. Schema mismatches, missing
  required fields, and invalid path IDs are reported there.
- The generated reference marks operations whose controller does not exist in
  this checkout as **Vaporware**. Check that status before building on an
  operation.
- The generated reference is the authority for the full operation list. This
  page documents the stable authentication, read, create, and update paths.

## Testing

The API tests use a disposable database and `Test::Mojo`:

```bash
createdb sreview-test
perl -Ilib scripts/sreview-config --action=initdb \
  --set="dbistring=dbi:Pg:dbname=sreview-test"
SREVIEWTEST_DB=sreview-test prove -lv t/110-api.t
```

For manual testing, use a temporary `api_key` and a disposable database.
Create an event, room, track, speaker, and talk as shown above, query the
talk by state, update it, and discard the database afterwards.

## See also

- [REST API reference](rest-api.md)
- [Authentication](../reference/web-ui/authentication.md)
- [Released metadata](../reference/web-ui/released-metadata.md)
- [The talk object and path model](lifecycle/talk-object.md)
- [Internal API overview](internal-api/index.md)
- [Testing](testing.md)
