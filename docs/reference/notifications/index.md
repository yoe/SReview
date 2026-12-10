# Notifications and announcements

**Audience:** administrators who want reviewers, speakers, or other systems
told when a preview or finished video is ready.

[`sreview-notify`](../cli/sreview-notify.md) runs the notification actions for
a talk. There are three notification types, selected by an optional prefix:

| Type | Prefix | State | URL | Actions |
|---|---|---|---|---|
| Review notification | `notify` (default) | `notification` | `/r/<nonce>` | `notify_actions` |
| Announcement | `announce` | `announcing` | `/r/<nonce>` | `announce_actions` |
| Final-review notification | `notify_final` | `notify_final` | `/f/<nonce>` | `notify_final_actions` |

The state order is:

```text
generating_previews -> notification -> preview
publishing -> notify_final -> finalreview
finalreview -> announcing -> transcribing
```

The `notification`, `announcing`, and `notify_final` states only run the
command if `state_actions` maps them to `sreview-notify`. The default state
actions skip `notification` and `announcing`; `notify_final` has no default
action at all.

## Actions

Each notification type has an action list. Supported actions are:

- `email`: send the configured email. See
  [email templates](../templates/email-templates.md).
- `command`: run the configured command arrays.

Actions run in list order. An unknown action aborts the command.

`sreview-notify` sets the talk's progress to `running` before the actions and
to `done` afterwards. It does not change the talk state; the dispatcher
advances the talk.

## Command actions

The command lists are:

| Type | Option |
|---|---|
| Review notification | `notify_commands` |
| Announcement | `announce_commands` |
| Final-review notification | `notify_final_commands` |

Each entry is an array of command components, and the whole list is an array
of those arrays. Every component is rendered as a Mojo::Template before the
command runs. Commands run without a shell, so quoting and shell expansion do
not apply.

The templates receive:

| Variable | Value |
|---|---|
| `$talk` | The [`SReview::Talk`](../../developer/internal-api/talk/) object. |
| `$title` | The talk title. |
| `$url` | The review or final-review URL. |
| `$overview` | The overview URL. |

The default command lists are `echo` placeholders. They do not notify
anything until you replace them.

Example: send a message to an IRC bot and write a marker file:

```perl
$notify_actions = ['command'];
$notify_commands = [
    ['/usr/local/bin/irc-notify', '#conference', '<%== $title %> is ready: <%== $url %>'],
    ['touch', '/var/lib/sreview/notified-<%== $talk->nonce %>'],
];
```

!!! warning "Command failures are not detected"

    `sreview-notify` runs each command with `system(@run)` and does not check
    the exit status. A failed command does not stop the remaining actions and
    still leaves progress `done`. Check the command output and any external
    effects.

## Email actions

The `email` action sends the type's body and subject templates to the talk's
speakers and track manager. The recipients, threading headers, transport, and
template variables are documented in
[email templates](../templates/email-templates.md).

Email is sent only when the action list contains `email` and the state action
runs `sreview-notify`.

For announcements, do not use `$url` in the template: it points to the review
page, not the published video. Use a method on `$talk` that returns the
published location, such as `eventurl` or `output_video_urls`. See
[email templates](../templates/email-templates.md).

## Replies

[`sreview-reply`](../cli/sreview-reply.md) composes a reply to a review
notification from an email client. It uses the talk nonce, includes the most
recent review comment, sends the reply to the recorded recipients, and can
store the reply as a new comment. It is intended for interactive use and does
not update the talk state or progress.

## Configuration

| Option | Default | Effect |
|---|---|---|
| `notify_actions`, `announce_actions`, `notify_final_actions` | `[]` | Actions for each notification type. |
| `notify_commands`, `announce_commands`, `notify_final_commands` | `echo` placeholders | Command arrays for the `command` action. |
| `notify_email_template`, `announce_email_template`, `notify_final_email_template` | _unset_ | Body templates, with `email_template` as fallback. |
| `notify_email_subject`, `announce_email_subject`, `notify_final_email_subject` | _unset_ | Subject templates. |
| `email_from` | _unset_ | Sender address and message-ID host. |
| `urlbase` | `""` | Public base URL for links. |
| `dbistring` | `dbi:Pg:dbname=sreview` | Database connection string. |

## Enabling notifications

A minimal review-notification setup:

```perl
$urlbase = 'https://review.example.org';
$notify_actions = ['email'];
$notify_email_template = '/etc/sreview/notify-email.txt';
$notify_email_subject = 'Review requested: <%== $title %>';
$email_from = 'SReview <sreview@example.org>';
```

Add `notification => 'sreview-notify <%== $talkid %>'` to your existing
`state_actions` map. Announcements and final-review notifications use the
same pattern with the `announce` and `notify_final` prefixes and their
corresponding state entries.

## Common failures

- **Nothing is sent.** The action list is empty, the state action still skips
  the state, or no action of the required type is configured.
- **The command action does nothing.** The command list is still the `echo`
  placeholder, or the action list does not contain `command`.
- **A command failed but progress is `done`.** Command exit status is not
  checked. Inspect the output and external effects.
- **No email is sent.** Check the action list, recipients, and the email
  template configuration; see [email templates](../templates/email-templates.md).
- **The links use the wrong host.** Set `urlbase` to the external URL.
- **Final-review notifications never run.** Configure the `notify_final`
  state action; it has no default.
- **Announcement links point at the review page.** That is the current
  behaviour: `announce` uses `/r/<nonce>`.

## See also

- [Send email notifications to speakers](../../how-to/email-notifications.md)
- [`sreview-notify`](../cli/sreview-notify.md)
- [`sreview-reply`](../cli/sreview-reply.md)
- [Email templates](../templates/email-templates.md)
- [State machine](../state-machine.md)
- [Configuration options](../configuration/all-options.md)
