<!--
Maintainer notes for the state diagram:

- Source of truth for state names and order:
  lib/SReview/Talk/State.pm and lib/SReview/Talk/Progress.pm.
- Source of truth for automatic transitions:
  state_next in lib/SReview/Db.pm and state_actions in
  lib/SReview/Config/Common.pm.
- Source of truth for human transitions:
  lib/SReview/Web/Controller/Review.pm,
  lib/SReview/Web/Controller/Finalreview.pm, and
  lib/SReview/Web/Controller/Inject.pm.
- Keep this diagram in sync with the transition table below.
- Keep Mermaid's default spacing. Do not add `nodeSpacing`/`rankSpacing`
  overrides; they did not improve the reciprocal preview/broken layout.
  Instead, keep labels short and route branching transitions through Mermaid
  `<<choice>>` nodes (the diamonds in the diagram). Declare them as:
      state preview_action <<choice>>
  Do not use `state "preview action" as preview_action <<choice>>`; that
  creates a second, disconnected normal state. Do not add a description line
  such as `preview_action : preview action`; that turns the diamond into an
  ordinary state. Label the deciding role with an attached note, for example
  `note right of preview_action : Reviewer decision`. Use the edge labels to
  describe the branches. Choice nodes are UI action hubs, not persisted talk
  states; they keep reciprocal transitions such as preview/broken from being
  drawn directly on top of each other.
- Check the rendered result with:
    mkdocs serve
  or the review build command.
- Validate all Mermaid blocks with the Mermaid CLI container:
    docker run --rm --entrypoint sh -v "$PWD:/work" -w /work \
      minlag/mermaid-cli:12.0.0 -c 'node docs/tools/check-mermaid.js'
  The `docs:mermaid` CI job runs the same check.
-->

# Talk and job states

SReview uses two state machines: a **talk state** that describes where a talk
is in the processing and review pipeline, and a **job progress** state that
describes whether the current step is waiting, scheduled, running, finished,
or failed.

The values are defined in [`SReview::Talk` state](https://metacpan.org/pod/SReview%3A%3ATalk#state) and
[`SReview::Talk` progress](https://metacpan.org/pod/SReview%3A%3ATalk#progress). The dispatcher advances a talk when its progress is
`done` and a matching action exists in `state_actions`.

## Talk states

The enum order is significant: `state_next` normally advances to the next
value in this table. The special cases are noted below.

| State | Purpose |
|---|---|
| `waiting_for_files` | Initial state. SReview is waiting until all required raw files for the talk have been detected. `sreview-detect` moves the talk forward when the recordings are available. |
| `cutting` | `sreview-cut` extracts the main, pre, and post video fragments from the raw recordings. |
| `generating_previews` | `sreview-previews` creates HTML5-compatible preview videos for review. |
| `notification` | A review notification should be sent. The default action is `sreview-skip`; configure `sreview-notify` or a custom action to actually notify reviewers. |
| `preview` | Human review. The reviewer can approve the talk, submit corrections for a re-cut, mark it broken, or request a complete reset. Approval leaves the state at `preview` with progress `done`, after which the dispatcher advances to `transcoding`. |
| `transcoding` | `sreview-transcode` produces the final output files, including credits and metadata. |
| `fixuping` | Optional custom post-processing state. There is no default action; configure it through `state_actions` if your workflow needs it. |
| `uploading` | The output should be published. `sreview-upload` can run upload actions; the default action is `sreview-skip`. |
| `publishing` | SReview waits for the published output to become visible. If `published_headers` and `eventurl_format` are configured, the dispatcher checks the published URL; otherwise the step completes automatically. |
| `notify_final` | A final-review notification should be sent. There is no default state action; configure one or use `sreview-notify` with the `notify_final` prefix. |
| `finalreview` | Human final review. Approval leaves the state at `finalreview` with progress `done`, after which the dispatcher advances to `announcing`. Requesting unpublishing moves the talk to `remove`. |
| `announcing` | The finished video should be announced. The default action is `sreview-skip`; configure `sreview-notify` with the `announce` prefix or a custom action. |
| `transcribing` | `sreview-transcribe` creates a transcription or subtitle output. |
| `syncing` | `sreview-upload` runs sync actions for the configured extensions. The state then advances to `done`. |
| `done` | The talk has completed successfully. This is a terminal state for normal processing. |
| `injecting` | An uploaded recording is being injected. `sreview-inject` processes the file; the state then jumps directly to `generating_previews`. |
| `remove` | A published output should be removed. `sreview-upload` can run removal actions; the state then advances to `removing`. |
| `removing` | SReview waits for removal to become visible. When it completes, the state returns to `waiting_for_files`. |
| `broken` | Administrative terminal state for recordings that cannot be used. A reviewer can move a preview into this state, and an administrator can reset a broken talk for another review or re-cut. |
| `needs_work` | Administrative terminal state for recordings that need significant manual work but may eventually be recoverable. |
| `lost` | Administrative terminal state confirming that a recording is permanently unusable. |
| `ignored` | Import-managed state for talks that disappeared from the schedule. Import restores them to `waiting_for_files` if they reappear, so do not use it for a scheduled talk that should not be processed. |
| `uninteresting` | Administrative terminal state for scheduled items with no useful content. |

### Transition notes

- `injecting` jumps directly to `generating_previews`.
- `remove` advances to `removing`; `removing` returns to `waiting_for_files`.
- `done` and all later states are terminal for `state_next`; they are not advanced automatically.
- A state with no matching `state_actions` entry waits indefinitely until an action is configured or an administrator changes it.
- Administrators can move talks between terminal states through the web interface or the API.

### Human review transitions

Review is not a single linear transition. The web controllers allow these
outgoing paths:

| From | Action | Result |
|---|---|---|
| `preview` | Approve the recording | State stays `preview`, progress becomes `done`; the dispatcher then advances to `transcoding`. At least one correction must exist. |
| `preview` | Submit corrections | State becomes `waiting_for_files`, progress `done`; the talk is re-cut. |
| `preview` | Mark as broken | State becomes `broken`. |
| `preview` | Complete reset | Corrections are cleared and the state becomes `cutting`. |
| `preview` | Upload a prerecorded asset | State becomes `injecting`; the dispatcher then runs the injection action. |
| `broken` | Submit corrections | State becomes `waiting_for_files`, progress `done`. |
| `broken` | Complete reset | State becomes `cutting`. |
| `broken` | Administrator reset | State becomes `preview`, progress `waiting`. |
| `finalreview` | Approve | State stays `finalreview`, progress becomes `done`; the dispatcher then advances to `announcing`. |
| `finalreview` | Request unpublishing | State becomes `remove`; removal then proceeds through `removing` to `waiting_for_files`. |

The review page is implemented in
[`SReview::Web::Controller::Review`](https://metacpan.org/pod/SReview%3A%3AWeb%3A%3AController%3A%3AReview),
final review in
[`SReview::Web::Controller::Finalreview`](https://metacpan.org/pod/SReview%3A%3AWeb%3A%3AController%3A%3AFinalreview),
and injection in
[`SReview::Web::Controller::Inject`](https://metacpan.org/pod/SReview%3A%3AWeb%3A%3AController%3A%3AInject).

The diamond nodes in the diagram are UI action hubs, not stored talk states.
They are used to keep the branching transitions readable.

```mermaid
stateDiagram-v2
    direction TB

    [*] --> waiting_for_files
    waiting_for_files --> cutting
    cutting --> generating_previews
    generating_previews --> notification
    notification --> preview

    %% Review actions are UI choices, not persisted talk states.
    state preview_action <<choice>>
    note right of preview_action : Reviewer decision
    preview --> preview_action
    preview_action --> transcoding : approve
    preview_action --> waiting_for_files : correct
    preview_action --> broken : broken
    preview_action --> cutting : reset
    preview_action --> injecting : inject

    state broken_action <<choice>>
    note right of broken_action : Admin/reviewer decision
    broken --> broken_action
    broken_action --> preview : admin reset
    broken_action --> waiting_for_files : correct
    broken_action --> cutting : reset

    %% Normal post-processing path
    transcoding --> fixuping
    fixuping --> uploading
    uploading --> publishing
    publishing --> notify_final
    notify_final --> finalreview

    state finalreview_action <<choice>>
    note right of finalreview_action : Final reviewer decision
    finalreview --> finalreview_action
    finalreview_action --> announcing : approve
    finalreview_action --> remove : unpublish

    announcing --> transcribing
    transcribing --> syncing
    syncing --> done

    injecting --> generating_previews
    remove --> removing
    removing --> waiting_for_files
    done --> [*]
```

Not every installation uses every state. The default `state_actions` mapping
skips states that are not relevant to a deployment.

## Job progress states

| Progress | Meaning |
|---|---|
| `waiting` | The talk is ready for the dispatcher or waiting for an external action such as human review. |
| `scheduled` | The dispatcher has selected the talk and is preparing to run its state action. |
| `running` | The state script or external process is currently active. |
| `done` | The state action finished successfully, or the external condition was satisfied. The dispatcher can then advance the talk state. |
| `failed` | The state action failed. The talk does not advance automatically. |

## Configuration and related commands

- `state_actions` maps talk states to commands. See
  [`SReview::Config::Common`](https://metacpan.org/pod/SReview%3A%3AConfig%3A%3ACommon).
- `sreview-dispatch` polls for work and advances states. See
  [sreview-dispatch](cli/sreview-dispatch.md).
- `sreview-skip` marks a state as done without doing work.
- `sreview-inject` handles the `injecting` state.
- `sreview-upload` handles upload, sync, and removal actions.

## See also

- [Add a state action](../developer/extension-recipes.md)
- [Talk state enum](../developer/internal-api/talk/state.md)
- [Progress enum](../developer/internal-api/talk/progress.md)
- [Command-line tools](cli/index.md)
- [sreview-dispatch](cli/sreview-dispatch.md)
- [sreview-inject](cli/sreview-inject.md)
- [sreview-upload](cli/sreview-upload.md)
- [`SReview::Talk`](https://metacpan.org/pod/SReview%3A%3ATalk)
- [`SReview::Talk::State`](https://metacpan.org/pod/SReview%3A%3ATalk%3A%3AState)
- [`SReview::Talk::Progress`](https://metacpan.org/pod/SReview%3A%3ATalk%3A%3AProgress)
- [`SReview::Config::Common`](https://metacpan.org/pod/SReview%3A%3AConfig%3A%3ACommon)
