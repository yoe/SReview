# Reverse proxy and static media

**Audience:** administrators who expose `sreview-web` through Apache, nginx,
or another reverse proxy.

`sreview-web` is a Hypnotoad application that normally listens on
`localhost:8080`. A reverse proxy provides TLS, the public hostname, and the
mapping for intermediate media files.

## Two things to proxy

The web application needs two URL groups:

1. the application itself, proxied to the Hypnotoad listener;
2. the intermediate collection, served as static files at `vid_prefix`.

`vid_prefix` is only a URL prefix. It does not make `sreview-web` serve or
proxy the files.

## Static media layout

The default `vid_prefix` is `/video`. With that value, the review page builds
URLs such as:

```text
/video/<relative_name>/main.webm
/video/<relative_name>/audio0.ogg
```

The proxy must map `/video/` to `pubdir`, for example
`/srv/sreview/web/public/`.

Two other arrangements are possible:

| Arrangement | `vid_prefix` | Static mapping |
|---|---|---|
| Same application, site root | empty string | `sreview-web` adds `pubdir` to its static paths and serves the files itself. Proxy everything. |
| Separate media host | full URL, such as `https://media.example.org/review` | That host serves the same relative paths. `sreview-web` does not proxy it. |

Do not add a trailing slash to `vid_prefix`; the templates add the separator.
When `vid_prefix` contains a host, the application adds that host to its
`media-src` Content-Security-Policy.

## Apache

The `sreview-web` package installs an example site at
`/etc/apache2/sites-available/sreview-web.conf`. It proxies the application to
`localhost:8080`, serves the public assets, aliases the JavaScript libraries,
and leaves `/video` to Apache.

For the default `/video` prefix, add an alias from the URL to `pubdir`:

```apache
Alias /video /srv/sreview/web/public
<Directory /srv/sreview/web/public>
    Require all granted
    Options +Indexes
</Directory>

ProxyPass /video !
ProxyPass /.well-known !
ProxyPass / http://127.0.0.1:8080/ keepalive=on
ProxyPassReverse / http://127.0.0.1:8080/
RequestHeader set X-Forwarded-Proto "https"
```

The packaged example also sets HSTS, `X-Frame-Options: DENY`, and
`X-Content-Type-Options: nosniff`. Replace the example hostname and enable
the TLS certificate directives before using it.

The application sets its own Content-Security-Policy. Do not add a second CSP
that removes `media-src` or the inline-script allowances the application
needs.

## nginx

An equivalent nginx configuration:

```nginx
server {
    listen 443 ssl;
    server_name sreview.example.org;

    client_max_body_size 2g;

    location /video/ {
        alias /srv/sreview/web/public/;
        autoindex on;
    }

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 300s;
        proxy_send_timeout 300s;
    }
}
```

`client_max_body_size` and the proxy timeouts matter for injection uploads:
the application accepts requests up to 2 GiB, and large uploads can take
longer than the default proxy timeout.

## TLS and headers

Terminate TLS at the proxy and forward plain HTTP to the local application.
Set `X-Forwarded-Proto` so the application knows the public scheme.

The packaged Apache example uses HSTS with a six-month max-age. Enable it only
after the site is permanently available over HTTPS.

## Public endpoints

`/released` is public unless the proxy restricts it. Review, final-review, and
injection links are bearer capabilities; the web application does not require
a login for them. Apply proxy-level access control only if that matches your
event's policy.

## Configuration

| Option | Effect |
|---|---|
| `vid_prefix` | URL prefix for intermediate files. Defaults to `/video`. |
| `pubdir` | Filesystem location of the intermediate collection. |
| `finalhosts` | Extra hosts added to the final-review `media-src` CSP. |
| `urlbase` | Public base URL used in notification links. |
| `web_pid_file` | PID file for the Hypnotoad service. |

## Common failures

- **The application returns 502 or connection refused.** The Hypnotoad
  service is not running or is not listening on the proxy target.
- **Videos and audio return 404.** `/video/` is not mapped to `pubdir`, or
  `vid_prefix` does not match the mapping.
- **Injection uploads return 413.** Raise the proxy request-body limit; the
  application itself allows up to 2 GiB.
- **Large uploads time out.** Raise the proxy read and send timeouts.
- **The video is blocked by CSP.** Keep the application's CSP and set
  `vid_prefix` or `finalhosts` so the media host is allowed.
- **Static JavaScript or CSS is missing.** Keep the aliases for Bootstrap,
  jQuery, Vue, and Font Awesome from the packaged example.
- **HTTP redirects loop.** Check the HTTP-to-HTTPS redirect and the forwarded
  scheme.
- **Notification links use the wrong hostname.** Set `urlbase`.

## See also

- [Debian packages](debian-packages.md)
- [Files and collections](../files/index.md)
- [Architecture and data model](../concepts/architecture.md#serving-the-intermediate-collection)
- [Released metadata](../web-ui/released-metadata.md)
- [Configuration options](../configuration/all-options.md)
