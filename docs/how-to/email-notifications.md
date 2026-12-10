# Send email notifications to speakers

**Goal:** email a talk's speakers when its preview is ready for review.

**Audience:** system administrators.

## When to use this

Use this when speakers should receive a review link and a short message as
soon as a preview is available. The same mechanism supports final-review
notifications and announcements; see
[Notifications and announcements](../reference/notifications/index.md).

## Prerequisites

- A working mail transport on the dispatcher or web host. SReview sends mail
  through `sendmail`; Debian's `exim4` package provides it.
- Speaker email addresses in the `speakers` table. Track managers are included
  in Cc when their track has an email address.
- A public `urlbase` so the review link in the message resolves for the
  recipient.
- Permission to edit `/etc/sreview/config.pm` and restart the services that
  read it.

## Steps

### 1. Check the mail transport

```bash
systemctl is-active exim4
command -v sendmail
```

Use the equivalent service and command for your mail transfer agent (MTA).
The `sreview` user must be able to invoke `sendmail`.

SReview sends through `Email::Sender::Simple`. To use a different transport
without changing the command, set the environment variables documented in
[Email::Sender::Manual::QuickStart](https://metacpan.org/pod/Email::Sender::Manual::QuickStart#specifying-transport-in-the-environment).
For a Simple Mail Transfer Protocol (SMTP) relay, set:

```bash
EMAIL_SENDER_TRANSPORT=SMTP
EMAIL_SENDER_TRANSPORT_host=smtp.example.org
EMAIL_SENDER_TRANSPORT_port=587
```

`EMAIL_SENDER_TRANSPORT=Maildir` sends to a local Maildir instead, which is
useful for auditing messages during a test.

### 2. Create the message template

Create `/etc/sreview/notify-email.txt`:

```text
Talk: <%== $title %>
Review: <%== $url %>
Overview: <%== $overview %>
```

`$title`, `$url`, `$overview`, and `$talk` are available. The full template
syntax and the announcement/final-review variants are documented in
[Email templates](../reference/templates/email-templates.md).

Make the file readable by the `sreview` user:

```bash
sudo chmod 644 /etc/sreview/notify-email.txt
```

### 3. Enable the email action

Edit `/etc/sreview/config.pm`:

```perl
$urlbase = 'https://review.example.org';

$notify_actions = ['email'];
$notify_email_template = '/etc/sreview/notify-email.txt';
$notify_email_subject = 'Review requested: <%== $title %>';
$email_from = 'SReview <sreview@example.org>';
```

`email_from` is required. Its address also supplies the host used in the
message ID. Set `urlbase` to the external URL that reviewers can reach, not a
localhost address.

### 4. Run notification from the dispatcher

The default `state_actions` map skips the `notification` state. Add an entry
while keeping the existing states:

```perl
$state_actions = {
    # ... existing entries ...
    notification => 'sreview-notify <%== $talkid %>',
};
```

`state_actions` replaces the whole map; do not drop the existing states.

The dispatcher now runs `sreview-notify` when a talk reaches `notification`.
That command sends the email, sets progress to `done`, and leaves the state
change to the dispatcher.

### 5. Test one talk by hand

```bash
sudo -u sreview sreview-notify 1
```

The command sets progress to `running` and then `done`. In the test, use a
speaker address that the local MTA can deliver to; do not send test mail to
real speakers.

The output includes the rendered message and a line like:

```text
sending email
```

## Verify

Check the command output, then confirm delivery through your MTA's queue,
logs, or local mailbox. For a local exim setup:

```bash
sudo cat /var/mail/tester
sudo journalctl -u exim4 --since '10 minutes ago'
```

The message should contain:

- the `From:` address from `email_from`;
- the speaker in `To:`;
- the subject rendered from `notify_email_subject`;
- the review URL and overview URL from the template.

Check that the review URL uses the public `urlbase` and ends in
`/r/<nonce>`.

To verify the real trigger, watch the dispatcher while a talk finishes
preview generation:

```bash
sudo journalctl -u sreview-dispatch -f
```

It should run the `notification` state action after `generating_previews`.

## Roll back

Remove `email` from `notify_actions`, or remove the `notification` entry from
`state_actions`, then restart the dispatcher and web service:

```bash
sudo systemctl restart sreview-dispatch sreview-web
```

Remove the template file if it is no longer used. Messages already sent
cannot be recalled.

## Notes

- Recipients are the talk's speakers. Track managers are added to Cc. If no
  speaker address exists, track managers become the primary recipients; if
  there are no addresses at all, the command logs that and sends nothing.
- Review links are bearer capabilities. Send them only to the intended
  recipients and use HTTPS.
- `sreview-notify` does not change the talk state; the dispatcher advances it.
  Running the command by hand changes progress to `running` and then `done`.
- The `notify` prefix is the review-ready notification. Use `announce` for a
  published video and `notify_final` for final review; each has its own action
  list and state entry.
- The email action uses `notify_email_template` or falls back to
  `email_template`. Subjects use the matching `*_email_subject` option.
- Tested on Debian 13 with SReview 0.11.1-1 and local exim4. A speaker address
  of `tester@localhost` received the message in `/var/mail/tester`; the body
  contained the talk title, review URL, and overview URL. The test speaker
  address, config, and talk progress were restored afterward.

## Related

- [Notifications and announcements](../reference/notifications/index.md)
- [Email templates](../reference/templates/email-templates.md)
- [`sreview-notify`](../reference/cli/sreview-notify.md)
- [`sreview-reply`](../reference/cli/sreview-reply.md)
- [State machine](../reference/state-machine.md)
- [Configure systemd services and cron](systemd-cron.md)
