# Email templates

**Audience:** administrators who configure review, final-review, or
announcement emails.

[`sreview-notify`](../cli/sreview-notify.md) sends email through the local
mail transport. The body comes from a Mojo::Template file; the subject comes
from an inline Mojo template. Three notification types exist:

| Prefix | Purpose | URL | Actions | Subject option |
|---|---|---|---|---|
| `notify` (default) | A preview is ready for review. | `/r/<nonce>` | `notify_actions` | `notify_email_subject` |
| `announce` | A finished video is available. | `/r/<nonce>` | `announce_actions` | `announce_email_subject` |
| `notify_final` | A finished video is ready for final review. | `/f/<nonce>` | `notify_final_actions` | `notify_final_email_subject` |

The overview URL is `<urlbase>/overview` in all three cases. `urlbase` is the
public base URL of SReview, with any trailing slash removed.

!!! warning "Do not use `$url` in announcement templates"

    For `announce`, `$url` points to the review page, not to the published
    video. Use a published-video source instead:

    - [`$talk->eventurl`](../../developer/internal-api/talk/#eventurl), which
      returns the talk page on the event website when `eventurl_format` is
      set;
    - an entry from
      [`$talk->output_video_urls`](../../developer/internal-api/talk/#output_video_urls),
      which contains published video URLs when `output_video_url_format` is
      set.

Email is sent only when the matching action list contains `email`. The
`notification`, `announcing`, and `notify_final` states must also run
`sreview-notify`; the default state action for the first two is
`sreview-skip`, and `notify_final` has no default action.

## Template variables

The body template is rendered with:

| Variable | Value |
|---|---|
| `$talk` | The [`SReview::Talk`](../../developer/internal-api/talk/) object. |
| `$title` | The talk title. |
| `$url` | The review or final-review URL for the talk. |
| `$overview` | The overview URL. |

The subject template receives only `$title`.

The body is sent as a plain-text email, not as HTML. Use `<%==` for raw text
and avoid HTML markup.

## Body templates

The body template is selected in this order:

1. the prefix-specific option, for example `notify_email_template`;
2. the shared `email_template` fallback.

The value can be a local file path or an `http://` or `https://` URL. A URL
template is downloaded before rendering.

Example plain-text body:

```text
The talk "<%== $title %>" is ready for review:

<%== $url %>

All talks: <%== $overview %>
```

### Conditional content for later review rounds

The `serial` correction is `0` for the first review and increases after each
submitted correction round. The other correction values are cumulative, so a
body template can show what has already been cut. Body templates are rendered
as a whole file, so multi-line Mojo blocks work:

```text
The talk "<%== $title %>" is ready for review:

<%== $url %>

All talks: <%== $overview %>

% my $serial = $talk->corrections->{serial} // 0;
% if ($serial > 0) {
This review follows <%== $serial %> earlier correction round(s).

Cumulative start offset: <%== $talk->corrections->{offset_start} %> s
Cumulative end offset:   <%== $talk->corrections->{offset_end} // 0 %> s
Net length change:       <%== $talk->corrections->{length_adj} %> s
Audio offset:            <%== $talk->corrections->{offset_audio} %> s
% }
```

`offset_start` and `offset_end` are accumulated start and end offsets in
seconds; `length_adj` is the resulting net change in duration. This lets the
recipient see that the review is for a talk that has already been corrected
rather than a first-pass review.

## Subject templates

Set the prefix-specific subject directly in the configuration:

```perl
$notify_email_subject = 'Review requested: <%== $title %>';
$announce_email_subject = 'Published: <%== $title %>';
$notify_final_email_subject = 'Final review requested: <%== $title %>';
```

There is no shared subject fallback. Set the subject option for every
notification type whose action list includes `email`.

## Recipients

The recipients come from the imported schedule:

- **To:** speakers with an email address.
- **Cc:** the track manager, if the talk has a track with an email address.
  The display name is prefixed with `responsible for track`.
- If there are no speaker addresses but there is a track manager, the track
  manager becomes the primary recipient.
- If no addresses are available, the command logs that fact and sends no
  email.

Commas are removed from recipient display names before the address is
formatted.

## Headers and threading

`email_from` supplies the `From:` header and its host is used in the
generated message IDs. It is required when email is enabled.

The `References` header chains previous review messages for the same talk,
using the talk nonce and correction serial. Announcements and final-review
messages adjust the reference number and use different message-ID tags:

| Prefix | Message-ID action tag |
|---|---|
| `notify` | `ntf` |
| `announce` | `ann` |
| `notify_final` | `fnt` |

The message IDs have the form:

```text
<sreview-<nonce>-<serial>-<tag>@<from-host>>
```

Email clients use these headers to group related messages into a thread.
Because every notification for a talk chains onto the previous ones,
reviewers see the original review request, later correction rounds,
announcements, and final-review messages together instead of as unrelated
emails. This is especially useful for talks that go through several
correction rounds.

## Enabling notifications

A minimal configuration for review notifications:

```perl
$urlbase = 'https://review.example.org';
$email_from = 'SReview <sreview@example.org>';
$notify_actions = ['email'];
$notify_email_template = '/etc/sreview/notify-email.txt';
$notify_email_subject = 'Review requested: <%== $title %>';
```

Add `notification => 'sreview-notify <%== $talkid %>'` to your existing
`state_actions` map.

For announcements and final review:

```perl
$announce_actions = ['email'];
$announce_email_template = '/etc/sreview/announce-email.txt';
$announce_email_subject = 'Published: <%== $title %>';

$notify_final_actions = ['email'];
$notify_final_email_template = '/etc/sreview/final-email.txt';
$notify_final_email_subject = 'Final review requested: <%== $title %>';
```

Add `announcing => 'sreview-notify <%== $talkid %> announce'` and
`notify_final => 'sreview-notify <%== $talkid %> notify_final'` to the same
`state_actions` map.

Command actions in the same lists receive the same body variables and are
run without a shell. See the
[`sreview-notify` reference](../cli/sreview-notify.md) for the command
action.

## Sending mail

SReview calls `Email::Sender::Simple` without choosing a transport. That
module normally selects the local Sendmail transport, so the host needs a
working mail transfer agent. SReview does not disable the module's transport
configuration: another transport can be selected through the mechanisms
documented in
[Email::Sender::Manual::QuickStart](https://metacpan.org/pod/Email%3A%3ASender%3A%3AManual%3A%3AQuickStart#specifying-transport-in-the-environment),
including its environment variables. SReview itself has no mail-transport
configuration options.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `urlbase` | `""` | Public base URL used in generated links. |
| `email_from` | _unset_ | `From:` address and host for message IDs. |
| `email_template` | _unset_ | Shared body template fallback. |
| `notify_email_template` | _unset_ | Body template for review notifications. |
| `announce_email_template` | _unset_ | Body template for announcements. |
| `notify_final_email_template` | _unset_ | Body template for final-review notifications. |
| `notify_email_subject` | _unset_ | Subject template for review notifications. |
| `announce_email_subject` | _unset_ | Subject template for announcements. |
| `notify_final_email_subject` | _unset_ | Subject template for final-review notifications. |
| `notify_actions`, `announce_actions`, `notify_final_actions` | `[]` | Actions to run; include `email` to send mail. |

## Common failures

- **No email is sent.** The action list does not contain `email`, the state
  action is still `sreview-skip`, or there are no recipients with addresses.
- **The command fails on the subject.** The prefix-specific subject is not
  set. There is no shared subject fallback.
- **The body is not found.** Set the prefix-specific body template or the
  shared `email_template`.
- **A URL template cannot be downloaded.** Check the URL and network access
  from the host running `sreview-notify`.
- **Links point to the wrong host.** Set `urlbase` to the external URL,
  without a trailing slash.
- **HTML tags appear literally in the email.** The body is sent as plain
  text.
- **Threading looks wrong.** Check the talk nonce, correction serial, and
  `email_from` host.
- **Nothing is delivered.** Check the transport selected by
  `Email::Sender::Simple` and the local mail system.

## See also

- [`sreview-notify`](../cli/sreview-notify.md)
- [`sreview-reply`](../cli/sreview-reply.md)
- [Templates overview](index.md)
- [State machine](../state-machine.md)
- [Configuration options](../configuration/all-options.md)
- [Mojo::Template](https://metacpan.org/pod/Mojo%3A%3ATemplate)
