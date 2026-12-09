# Put SReview behind a TLS reverse proxy

**Goal:** expose SReview over HTTPS through Apache while keeping the
application on localhost.

**Audience:** Debian system administrators.

## When to use this

Use this when reviewers reach SReview over a network. A local lab can use
`http://127.0.0.1:8080` directly, but production review links should use
HTTPS.

For more detail on both servers, see the
[reverse proxy reference](../reference/deployment/reverse-proxy.md).

## Prerequisites

- A working SReview installation with `sreview-web` on `127.0.0.1:8080`.
- A DNS name for the service, for example `sreview.example.org`.
- Root or sudo access.
- Ports 80 and 443 available.
- A certificate: a real one for production, or a self-signed one for testing.

## Steps

### 1. Install Apache and OpenSSL

```bash
sudo apt update
sudo apt install -y --no-install-recommends apache2 openssl
```

### 2. Create a test certificate

Skip this and use your CA-issued certificate in production.

```bash
sudo mkdir -p /etc/ssl/sreview
sudo openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout /etc/ssl/sreview/sreview.key \
  -out /etc/ssl/sreview/sreview.crt \
  -subj '/CN=sreview.example.org'
```

### 3. Configure the packaged Apache site

Enable the required modules and disable the default site:

```bash
sudo a2enmod ssl proxy proxy_http headers
sudo a2dissite 000-default
```

The `sreview-web` package ships
`/etc/apache2/sites-available/sreview-web.conf`. Edit that file instead of
creating a new virtual host:

- change both `ServerName` directives and the redirect URL from
  `sreview.example.com` to your hostname;
- uncomment `SSLCertificateFile` and `SSLCertificateKeyFile`, and point them
  at your certificate.

The shipped file already contains the `/video/` alias to
`/srv/sreview/web/public`, the upload size limit, proxy timeouts, security
headers, JavaScript aliases, and the proxy to `127.0.0.1:8080`.

### 4. Enable and reload

```bash
sudo a2ensite sreview-web
sudo apache2ctl configtest
sudo systemctl reload apache2
```

### 5. Point SReview at the public URL

```bash
sudo sreview-config \
  --set=vid_prefix=/video \
  --set=urlbase=https://sreview.example.org \
  --action=update
sudo systemctl restart sreview-web
```

`vid_prefix` makes review pages request media under `/video/`, which Apache
maps to `pubdir`. `urlbase` is used in notification links.

### 6. Verify

```bash
curl -k -s --resolve sreview.example.org:443:127.0.0.1 \
  -o /dev/null -w 'https=%{http_code}\n' \
  https://sreview.example.org/

curl -k -s --resolve sreview.example.org:443:127.0.0.1 \
  -o /dev/null -w 'released=%{http_code}\n' \
  https://sreview.example.org/released

curl -s -H 'Host: sreview.example.org' \
  -o /dev/null -w 'redirect=%{http_code}\n' \
  http://127.0.0.1/
```

Expected: `200`, `200`, and `301`.

To test the media mapping, create a marker file and request it:

```bash
echo test | sudo tee /srv/sreview/web/public/proxy-test.txt
curl -k -s --resolve sreview.example.org:443:127.0.0.1 \
  https://sreview.example.org/video/proxy-test.txt
```

## nginx alternative

Use this instead of the Apache steps 1–4. Reuse the certificate from step 2,
and run the SReview configuration and verification steps afterwards.

### N1. Install nginx

```bash
sudo apt update
sudo apt install -y --no-install-recommends nginx openssl
```

### N2. Configure nginx

Create `/etc/nginx/sites-available/sreview`:

```nginx
server {
    listen 80;
    server_name sreview.example.org;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name sreview.example.org;
    ssl_certificate /etc/ssl/sreview/sreview.crt;
    ssl_certificate_key /etc/ssl/sreview/sreview.key;

    client_max_body_size 2g;

    location /video/ {
        alias /srv/sreview/web/public/;
        autoindex off;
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

`client_max_body_size` and the timeouts matter for injection uploads.
`autoindex off` prevents directory listing of the intermediate collection.

### N3. Enable and reload

```bash
sudo ln -sf /etc/nginx/sites-available/sreview /etc/nginx/sites-enabled/sreview
sudo nginx -t
sudo systemctl reload nginx
```

Then run the SReview configuration and verification steps from the Apache
path.

To roll back nginx:

```bash
sudo rm -f /etc/nginx/sites-enabled/sreview
sudo systemctl reload nginx
sudo sreview-config --set=vid_prefix=/video --set=urlbase= --action=update
sudo systemctl restart sreview-web
```

## Roll back

```bash
sudo a2dissite sreview-web
sudo systemctl reload apache2
sudo sreview-config --set=vid_prefix=/video --set=urlbase= --action=update
sudo systemctl restart sreview-web
```

Remove the certificate files and any nginx configuration if they are no
longer needed.

## Notes

- Use a CA-issued certificate in production. The self-signed certificate
  produces browser warnings.
- Do not expose port `8080` to untrusted networks.
- Keep `Options -Indexes`/`autoindex off`; review media should not be
  enumerable.
- If you change the public hostname, update `urlbase` and re-send notification
  links.
- Tested on Debian 13 (Trixie) with SReview 0.11.1-1 on 2026-12-09: the
  packaged Apache site, nginx, `/video/` static mapping, HTTP-to-HTTPS
  redirect, `/`, `/released`, and a marker file under `/video/`.

## Related

- [Reverse proxy reference](../reference/deployment/reverse-proxy.md)
- [Single-host installation](install-single-host.md)
- [Authentication](../reference/web-ui/authentication.md)
- [Configuration options](../reference/configuration/all-options.md)
