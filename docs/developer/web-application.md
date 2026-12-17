# Web application internals

**Audience:** developers who change the SReview web interface or API.

SReview's web application is a Mojolicious application defined in
`lib/SReview/Web.pm` and started by `web/sreview-web`. This page describes the
SReview-specific wiring: startup, helpers, route groups, controllers,
templates, frontend assets, and the login/API-key flow.

For Mojolicious itself, use the upstream guides rather than this page:

- [Mojolicious tutorial](https://docs.mojolicious.org/Mojolicious/Guides/Tutorial)
- [Growing a Mojolicious application](https://docs.mojolicious.org/Mojolicious/Guides/Growing)
- [Routing](https://docs.mojolicious.org/Mojolicious/Guides/Routing)
- [Rendering](https://docs.mojolicious.org/Mojolicious/Guides/Rendering)
- [Sessions](https://docs.mojolicious.org/Mojolicious/Guides/Sessions)
- [Testing](https://docs.mojolicious.org/Mojolicious/Guides/Testing)

## Startup

`SReview::Web::startup` runs these SReview-specific steps:

1. initializes the OpenAPI plugin through `SReview::API::init`;
2. loads `SReview::Config::Common`;
3. sets the maximum request size to 2 GiB for video uploads;
4. maps `web_pid_file` to the Hypnotoad PID file;
5. refuses to start while `secret` is the insecure default;
6. initializes and migrates the database with `SReview::Db::init`;
7. adds the installed and source template and static paths;
8. adds the intermediate collection (`pubdir`) as a static path;
9. installs the content-security policy hook;
10. registers helpers;
11. defines the routes.

The template paths are `/usr/share/sreview/templates` when installed and
`./templates` in a source checkout. Static paths include the packaged
`public` and JavaScript directories, the source `public` directory, and
`pubdir` for review media.

The content-security policy starts from `default-src 'none'`. `media-src` is
`'self'` unless `vid_prefix` is an absolute URL, in which case its host is
used; `finalhosts` is appended when set. The policy also covers scripts,
styles, images, connections, and frame ancestors. If a page needs another
external resource, change the policy deliberately rather than disabling it.

## Helpers

| Helper | Purpose |
|---|---|
| `dbh` | Returns a DBI handle from a process-local `Mojo::Pg` object. |
| `srconfig` | Returns the loaded `SReview::Config` object. |
| `eventid` | Returns the configured event ID. If `event` is unset, it uses the highest event ID in the database. |
| `version` | Returns `git describe`, `GIT_DESCRIBE`, the OpenShift build commit, or the module version. |

Two older helpers remain in `SReview::Web`:

- `talk_update` is the legacy review-update helper used by the old
  `/talk_update` route. Current review updates go through the review
  controller.
- `auth_scope` is a legacy scope check. Current controllers use route
  `under` guards and `SReview::Access::admin_for`.

Do not build new behaviour on the legacy helpers. They are kept for older
routes and may be removed.

## Routes, controllers, and API

Routes are grouped with Mojolicious `under` blocks:

- public routes, including `/`, `/overview`, login, review, final review,
  injection, and `/released`;
- `/volunteer`, which requires a session;
- `/admin`, which requires a session and rejects volunteers;
- `/admin/system`, which additionally requires the administrator flag.

Controllers live in `lib/SReview/Web/Controller/`. A route can name a
controller and action, or use an inline handler for a small page. See the
[web controllers reference](internal-api/controllers/index.md) for the
individual controller pages. The fallback route redirects unknown paths to
`/overview`.

The supported route list and their authentication requirements are in
[Web routes](../reference/web-ui/routes.md). Some older routes remain in
`lib/SReview/Web.pm` but are not part of the current workflow; do not add new
dependencies on a route that the reference does not list.

The API is mounted under `/api/v1`. `SReview::API` embeds the OpenAPI
specification and installs the validation and security plugin. API
operations name a controller and action in the `x-mojo-to` field. See the
generated [REST API reference](rest-api.md) and the
[authentication reference](../reference/web-ui/authentication.md).

## Templates and frontend assets

Templates live in `web/templates`. The two layouts are:

- `default`, used by public, review, and final-review pages;
- `admin`, used by volunteer and administration pages.

Controllers choose a template with `render` and can select a variant. The
review controller, for example, selects variants such as the full review
form, the confirmation form, preparing, transcode, and done pages from the
`review/` directory.

Templates receive values through the stash. Common values include `talk`,
`stylesheets`, `scripts_extra`, `admin`, and `fluid`. Use the stash for
values a template needs; do not query the database from a template.

Frontend files live in `web/public`. `overview.js` contains the Vue overview
application, while `review.css`, `style.css`, `credits.js`, and
`mangler.js` provide page-specific assets. The layouts load Bootstrap,
jQuery, Popper, and Font Awesome from the packaged static paths. The overview
template adds Vue through `scripts_extra`. There is no JavaScript build step
in the normal checkout.

## Sessions, authentication, and API keys

`POST /login_post` checks the email and password against the `users` table.
On success it stores the user ID, email, administrator flag, volunteer flag,
name, and room in the session.

- A volunteer is redirected to `/volunteer/list`.
- A non-volunteer administrator is redirected to `/overview` and receives an
  `sreview_api_key` cookie.
- Other non-volunteer users are redirected to `/overview` without an API key.

!!! bug "API key access is not restricted to administrators"

    `POST /login_post` currently issues a session API key to every
    non-volunteer account, and the API accepts any valid session key without
    an administrator check. Only administrator accounts should receive a
    session key and use API-key-protected operations.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/27)

The API accepts `X-SReview-Key`. The overview frontend reads the session's
`sreview_api_key` cookie and sends it in that header. If the session contains
an API key and the header is present, the two must match; otherwise the header
is compared with the global `api_key` configuration. A session key does not
replace the header. Review, final-review, and injection links are bearer
capabilities; see [Authentication](../reference/web-ui/authentication.md).

Administrator and room-scope checks use `SReview::Access::admin_for`.
Volunteer and administrator route groups use `under` guards rather than
per-controller checks. When adding a route, put it in the correct group and
add the same guard to related routes.

## Adding a route or page

Use this sequence:

1. Add the route in `lib/SReview/Web.pm`, inside the appropriate `under`
   block. Use the reference routes page to confirm the URL and access level.
2. Add or extend a controller in `lib/SReview/Web/Controller/`. Load talks
   through `SReview::Talk` and files through `SReview::Files::Factory`.
3. Add the template under `web/templates`, choosing the `default` or `admin`
   layout and any variants.
4. Add frontend assets under `web/public` only when the page needs them.
5. Update [Web routes](../reference/web-ui/routes.md) and, if access changes,
   [Authentication](../reference/web-ui/authentication.md).
6. Add a Test::Mojo test or extend `t/100-mojo.t` or `t/110-api.t`.
7. Run the web and API tests and the strict documentation build.

Do not add new code to a legacy inline route or helper just because it is
nearby. Prefer a controller and the current authorization helpers.

## Testing

Use a disposable database. The web tests initialize and clobber it:

```bash
createdb sreview-test
perl -Ilib scripts/sreview-config --action=initdb \
  --set="dbistring=dbi:Pg:dbname=sreview-test"
SREVIEWTEST_DB=sreview-test prove -lv t/100-mojo.t t/110-api.t
```

The tests create a temporary `config.pm` in the checkout and a `web/t`
symlink. Remove both afterwards if they were not already present.

!!! note "OpenAPI schema cache"

    The web and API tests load the OpenAPI 3 metaschema through
    `JSON::Validator`. If the schema is not cached and its upstream URL is
    unavailable, the tests fail before running. Use a local
    `JSON_VALIDATOR_CACHE_PATH` or the CI image that provides the schema.

## Caveats

- Keep the content-security policy restrictive when adding external media.
- Use `SReview::Access` and route guards for authorization.
- The presence of a route in `Web.pm` does not make it a supported public
  route; check the reference routes page.
- Use `SReview::Talk` and the Files API instead of direct SQL or collection
  paths in controllers.
- The web application runs the database migrations at startup; a failed
  migration prevents the service from starting.

## See also

- [Web routes](../reference/web-ui/routes.md)
- [Authentication](../reference/web-ui/authentication.md)
- [Reviewing a talk](../reference/web-ui/review-workflow.md)
- [Released metadata](../reference/web-ui/released-metadata.md)
- [Architecture and module map](architecture.md)
- [The talk object and path model](lifecycle/talk-object.md)
- [REST API reference](rest-api.md)
- [Testing](testing.md)
