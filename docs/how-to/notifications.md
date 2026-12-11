# Configure notifications

**Goal:** notify speakers and reviewers by email or chat when a preview,
final review, or published video is ready.

**Audience:** system administrators.

## When to use this

SReview can notify people at three points:

| Type | Prefix | State | Link | Action options |
|---|---|---|---|---|
| Review ready | `notify` (default) | `notification` | `/r/<nonce>` | `notify_actions`, `notify_commands` |
| Final review ready | `notify_final` | `notify_final` | `/f/<nonce>` | `notify_final_actions`, `notify_final_commands` |
| Video published | `announce` | `announcing` | `/r/<nonce>` | `announce_actions`, `announce_commands` |

Email goes to the talk's speakers, with track managers in Cc. Chat delivery is
done by a command that calls a bot or webhook. You can use email, one or more
commands, or both for the same notification.

For the command and template reference, see
[Notifications and announcements](../reference/notifications/index.md) and
[Email templates](../reference/templates/email-templates.md).

## Prerequisites

- A way to send mail that is supported by `Email::Sender::Simple` if you use
  email. It defaults to `sendmail`; alternatives are covered in step 2.
- Speaker email addresses in the `speakers` table, or track manager addresses
  when the track is the intended recipient.
- A bot or webhook endpoint and any credentials it needs.
- `curl` or the bot's command-line client available to the `sreview` user.
- A public `urlbase` so links in messages resolve for recipients.
- Permission to edit `/etc/sreview/config.pm` and restart the dispatcher.

## Steps

### 1. Choose the channels

Use the action list for each notification type. For example:

```perl
$notify_actions = ['email'];                 # email only
# $notify_actions = ['command'];             # chat only
# $notify_actions = ['email', 'command'];    # both
```

Actions run in list order. Multiple `command` entries in a command list also
run in order, so one notification can send email and post to one or more chat
channels.

### 2. Choose the mail transport

If you use email, `Email::Sender::Simple` defaults to the `sendmail`
transport. Check the command and its service:

```bash
systemctl is-active exim4
command -v sendmail
```

Use the equivalent service and command for your mail transfer agent (MTA).
The `sreview` user must be able to invoke `sendmail`.

To use a different transport, set the environment variables documented in
[Email::Sender::Manual::QuickStart](https://metacpan.org/pod/Email::Sender::Manual::QuickStart#specifying-transport-in-the-environment).
For a Simple Mail Transfer Protocol (SMTP) relay, set:

```bash
EMAIL_SENDER_TRANSPORT=SMTP
EMAIL_SENDER_TRANSPORT_host=smtp.example.org
EMAIL_SENDER_TRANSPORT_port=587
```

`EMAIL_SENDER_TRANSPORT=Maildir` sends to a local Maildir instead, which is
useful for auditing messages during a test.

### 3. Create the email body template

Create `/etc/sreview/notify-email.txt`:

```text
Talk: <%== $title %>
Review: <%== $url %>
Overview: <%== $overview %>
```

`$title`, `$url`, `$overview`, and `$talk` are available. Make the file
readable by `sreview`:

```bash
sudo chmod 644 /etc/sreview/notify-email.txt
```

For announcements, do not use `$url`: it still points at the review page.
Use `$talk->eventurl` or `$talk->output_video_urls` to link the published
video. See [Email templates](../reference/templates/email-templates.md).

### 4. Configure email

Edit `/etc/sreview/config.pm`:

```perl
$urlbase = 'https://review.example.org';
$email_from = 'SReview <sreview@example.org>';

$notify_actions = ['email'];
$notify_email_template = '/etc/sreview/notify-email.txt';
$notify_email_subject = 'Review requested: <%== $title %>';
```

`email_from` is required. Its address also supplies the host used in the
message ID. Set `urlbase` to the external URL reviewers can reach.

The other notification types use their own options:

```perl
$notify_final_actions = ['email'];
$notify_final_email_template = '/etc/sreview/notify-email.txt';
$notify_final_email_subject = 'Final review: <%== $title %>';

$announce_actions = ['email'];
$announce_email_template = '/etc/sreview/announce-email.txt';
$announce_email_subject = 'Published: <%== $title %>';
```

Each prefix falls back to `email_template` if its template is unset.

### 5. Configure a chat command

Call `curl` or the bot directly; no wrapper script is needed. For a generic
webhook:

```perl
$notify_actions = ['email', 'command'];
$notify_commands = [
    ['/usr/bin/curl', '-fsS', '-X', 'POST',
     '--data-binary',
     '<%== $title %> is ready: <%== $url %>',
     'https://chat.example.org/hook'],
];
```

For an Internet Relay Chat (IRC) bot:

```perl
$notify_commands = [
    ['/usr/local/bin/irc-notify', '#conference',
     '<%== $title %> is ready: <%== $url %>'],
];
```

Each command is an array of components. Every component is rendered as
Mojo::Template, then passed as one argument to the command without a shell.
Spaces inside a component are preserved as part of that argument.

Add more than one command array to send to several destinations:

```perl
$notify_commands = [
    ['/usr/bin/curl', '-fsS', '-X', 'POST', '--data-binary',
     '<%== $title %> is ready: <%== $url %>',
     'https://chat.example.org/hook'],
    ['/usr/local/bin/irc-notify', '#conference',
     '<%== $title %> is ready: <%== $url %>'],
];
```

For final-review and announcement chat, use `notify_final_commands` and
`announce_commands`. Adapt `curl` to the service; a JSON (JavaScript Object
Notation) webhook needs its content type and JSON payload. Keep tokens in
`/etc/sreview/config.pm` or another trusted, non-world-readable location.

### 6. Enable the state actions

The default `state_actions` map skips `notification` and `announcing`;
`notify_final` has no default. Add all three while keeping the existing
entries:

```perl
$state_actions = {
    # ... existing entries ...
    notification => 'sreview-notify <%== $talkid %>',
    notify_final => 'sreview-notify <%== $talkid %> notify_final',
    announcing   => 'sreview-notify <%== $talkid %> announce',
};
```

`state_actions` replaces the whole map; do not drop the other states.

### 7. Test the notification types

Run each type by hand against a test talk. These commands set progress to
`running` and then `done`; they do not change the talk state.

```bash
sudo -u sreview sreview-notify 1
sudo -u sreview sreview-notify 1 notify_final
sudo -u sreview sreview-notify 1 announce
```

In the test, use a speaker address the local MTA can deliver to, and remove
test chat messages afterward.

## Verify

Check the mail queue, local mailbox, or MTA log. For a local exim setup:

```bash
sudo cat /var/mail/tester
sudo journalctl -u exim4 --since '10 minutes ago'
```

The messages should show:

- the `From:` address from `email_from`;
- the speaker in `To:`;
- the subject rendered from the type's subject option;
- `/r/<nonce>` for review and announcement messages, or `/f/<nonce>` for
  final review.

Check the chat receiver log for one request per configured command. With
`notify_actions = ['email', 'command']` and two command arrays, one
notification produces one email and two chat requests.

For the real trigger, watch the dispatcher while a talk moves through the
states:

```bash
sudo journalctl -u sreview-dispatch -f
```

## Roll back

Remove the relevant action from the type's action list, or remove its state
entry, then restart the dispatcher:

```bash
sudo systemctl restart sreview-dispatch
```

Remove unused templates. Messages already sent or posted cannot be recalled.

## Notes

- Multiple actions are supported. `['email', 'command']` sends both; several
  command arrays send to several destinations. Actions and commands run in
  order.
- Email recipients are the talk's speakers, with track managers in Cc. If no
  speaker address exists, track managers become the primary recipients; if
  there are no addresses, the command logs that and sends nothing.
- Review links are bearer capabilities. Send them only to the intended
  recipients and use HTTPS.
- Commands run without a shell. Put quoting or JSON encoding inside the
  component and match the service's expected request format.
- `sreview-notify` does not check command exit status. Use `curl -f` and
  monitor the chat service or dispatcher log; a failed command still leaves
  progress `done`.
- Announcement links point at the review page, not the published video. Use
  `$talk->eventurl` or `$talk->output_video_urls` in the announcement
  template.
- Tested on Debian 13 with SReview 0.11.1-1 and local exim4. Review,
  final-review, and announcement emails were delivered with `/r/` and `/f/`
  links as expected. A combined `['email', 'command']` notification sent one
  email and ran two command arrays. Test addresses, templates,
  configuration, and talk progress were restored afterward.

## Related

- [Notifications and announcements](../reference/notifications/index.md)
- [Email templates](../reference/templates/email-templates.md)
- [`sreview-notify`](../reference/cli/sreview-notify.md)
- [`sreview-reply`](../reference/cli/sreview-reply.md)
- [State machine](../reference/state-machine.md)
- [Configure systemd services and cron](systemd-cron.md)
