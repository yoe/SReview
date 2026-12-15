# Web controllers

**Audience:** developers who add or change web pages or API operations.

Controllers live in `lib/SReview/Web/Controller/`. Browser controllers render
Mojolicious templates; API controllers implement operations from the embedded
OpenAPI specification.

The routes themselves are defined in `lib/SReview/Web.pm`. API operations use
the `x-mojo-to` controller/action mapping in `lib/SReview/API.pm`; they are not
separate routes. See [Web application internals](../../web-application.md) and
[Web routes](../../../reference/web-ui/routes.md).

## Browser controllers

| Controller | Responsibility |
|---|---|
| [Admin](admin.md) | Legacy administrator talk list. |
| [CreditPreviews](credit-previews.md) | Serve rendered pre, post, and apology credit previews. |
| [Finalreview](finalreview.md) | Final-review page and decisions. |
| [Inject](inject.md) | Recording injection page and uploads. |
| [Review](review.md) | Preview review page, corrections, comments, and reset decisions. |
| [Schedule](schedule.md) | Legacy schedule-management page. |
| [Volunteer](volunteer.md) | Volunteer review queue and talk claiming. |

## API controllers

| Controller | Responsibility |
|---|---|
| [Config](config.md) | Active-event configuration and state legend. |
| [Event](event.md) | Event CRUD and overview data. |
| [Room](room.md) | Room CRUD and listing. |
| [Speaker](speaker.md) | Speaker CRUD, search, and per-talk links. |
| [Talk](talk.md) | Talk CRUD, states, speakers, corrections, and relative names. |
| [Track](track.md) | Track CRUD and listing. |
| [User](user.md) | User CRUD, login, and logout. |

## Common patterns

API actions generally start with:

```perl
my $c = shift->openapi->valid_input or return;
```

Then they use `db_query`, `add_with_json`, `update_with_json`, or
`delete_with_query` from `SReview::API::Helpers`, and finish with:

```perl
$c->render(openapi => $result);
```

Browser controllers load talks through `SReview::Talk`, use
`SReview::Access::admin_for` for administrator checks, and render a template
variant. Use the Files API for any collection access.

Legacy controllers such as `Admin` and `Schedule` are kept for older routes.
New work should follow the current review/overview patterns and the supported
routes reference.

## See also

- [Web application internals](../../web-application.md)
- [Web routes](../../../reference/web-ui/routes.md)
- [Authentication](../../../reference/web-ui/authentication.md)
- [REST API reference](../../rest-api.md)
- [Internal API overview](../index.md)
- [Architecture and module map](../../architecture.md)
