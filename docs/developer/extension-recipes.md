# Extension recipes

**Audience:** developers who add behaviour to SReview without changing the
core state scripts.

Each recipe names the extension point, the configuration, the file-access
rule, and the tests that cover it.

## Add a state action

**Goal:** run a custom command when a talk reaches a particular state.

Use this when a talk needs work that no built-in state script performs, such
as publishing to a local catalogue, generating an extra artefact, or calling
an external service.

### How the dispatcher finds the action

`sreview-dispatch` reads the `state_actions` hash. A key is a talk state and
its value is a command. For each loop it selects talks that:

- are in a state present in `state_actions`;
- have progress `waiting`;
- belong to the configured `event`;
- match `dispatch_require_flags` and `dispatch_ignore_flags`, when set;
- fit within `query_limit`.

For each selected talk, the dispatcher sets progress to `scheduled`, renders
the command as a Mojo::Template, and runs it. The command can use these
variables:

| Variable | Value |
|---|---|
| `$talkid` | The database ID of the talk. |
| `$room` | The room name. |
| `$length` | The scheduled talk length in seconds. |
| `$output_dir` | The `script_output` directory. |

The dispatcher runs the rendered command through the shell. Quote paths and
arguments that may contain spaces or shell metacharacters.

When `sreview-dispatch` runs the action directly, it does not inspect the
command's exit status. When a DRM such as Grid Engine, Slurm, or Kubernetes
runs the action, the dispatcher submits a job and only sees the submission
command's status, not the job's exit status. An action therefore cannot rely
on its exit status to tell SReview that it succeeded or failed; it must
update the talk's progress in the database.

### Use the Files API, never direct paths

!!! warning "Do not open collection paths directly"

    Never open a path under `inputglob`, `pubdir`, `outputdir`, or an extra
    collection directly. Use [`SReview::Files::Factory`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3AFactory)
    to obtain the collection, then use the collection and file objects it
    returns.

Direct access only works for the `direct` backend. It breaks S3, SFTP, and
HTTP collections, and it bypasses the relative-name contract that lets
different hosts use different storage backends. The `filename` property is
the only local path an action should pass to a media tool; for a remote
backend it may be a downloaded temporary file.

The normal pattern is:

```perl
use SReview::Config::Common;
use SReview::Files::Factory;

my $config = SReview::Config::Common::setup;
my $output = SReview::Files::Factory->create(
    'output',
    $config->get('outputdir'),
);
```

Use the collection name that matches your work:

| Collection | Base value |
|---|---|
| `input` | `$config->get('inputglob')` |
| `intermediate` | `$config->get('pubdir')` |
| `output` | `$config->get('outputdir')` |
| extra collection | The entry for that collection in `extra_collections` |

Collection methods include `children`, `get_file`, `add_file`, `has_file`,
and `delete_files`. File objects provide `relname`, `filename`, `basepath`,
`store_file`, and `delete`. See
[Files and collections](../reference/files/index.md) and the
[internal API overview](internal-api/index.md#files-and-collections).

### Example action script

This example writes a marker file through the output collection. Replace the
marker with the real work; keep the collection and file handling.

```perl
#!/usr/bin/perl
use strict;
use warnings;

use SReview::Config::Common;
use SReview::Files::Factory;
use SReview::Talk;

my $talkid = shift @ARGV or die "usage: $0 <talkid>\n";
my $config = SReview::Config::Common::setup;
my $talk = SReview::Talk->new(talkid => $talkid);
my $state = "" . $talk->state;

my $output = SReview::Files::Factory->create(
    'output',
    $config->get('outputdir'),
);

my $marker = $output->add_file(
    relname => $talk->relative_name . '.action-ran',
);

open my $fh, '>', $marker->filename
    or die "could not write " . $marker->filename . ": $!\n";
print {$fh} "state action ran for talk $talkid\n";
close $fh or die "could not close " . $marker->filename . ": $!\n";

$marker->store_file;
$talk->state_done($state);
```

`state_done` sets progress to `done` only if the talk is still in the same
state. That avoids marking a talk done after it has moved on.

To read an existing file, obtain it by its collection-relative name:

```perl
my $input = SReview::Files::Factory->create(
    'intermediate',
    $config->get('pubdir'),
);
my $file = $input->get_file(relname => $relname);
open my $in, '<', $file->filename or die "could not read $relname: $!\n";
```

`$relname` is the name stored in the database or returned by a collection
listing. Do not build it from an absolute filesystem path.

### Report progress while running

A long-running action can update the talk's `perc`, `current_step`, and
`total_steps` values while it works. `sreview-transcode` is currently the
only command that does this. The intention is to add similar reporting to
other commands where possible.

An action that cannot provide meaningful progress information does not need
to report any; setting progress to `done` or `failed` at the end is
sufficient.

### Handle failure

If the work fails, set progress to `failed`. A non-zero exit status is useful
to the surrounding scheduler or operator, but SReview does not use it to
update the talk. The dispatcher does not do this for you.

```perl
eval {
    # Do the work here.
    1;
} or do {
    my $error = $@ || "unknown error\n";
    warn $error;
    $talk->set_state($state, 'failed');
    exit 1;
};
```

### Configure the action

Add the action to `/etc/sreview/config.pm` or to the configuration file used
by the dispatcher you are testing:

```perl
$state_actions->{syncing} =
    '/usr/local/bin/sreview-example-action <%== $talkid %>';
```

Keep the other entries. Assigning a new hash would replace the built-in
actions. The command must be executable by the user that runs the dispatcher.

If the action should ship with SReview, consider updating the `state_actions`
default in `lib/SReview/Config/Common.pm` so it is available without local
configuration.

### Add a new state

If the action needs a state that does not exist yet:

1. add the state to `lib/SReview/Talk/State.pm` in the correct order;
2. add the database enum value using the
   [database migration guide](database-migrations.md);
3. add the `state_actions` entry;
4. update `docs/reference/state-machine.md` and
   `docs/reference/database/schema.md`.

The enum order matters. `state_next` derives the next state from
`enum_range`, and comparisons such as "before preview" depend on the order.
Inserting a state in the middle changes transitions for existing talks.

### Test the action

Use a disposable database and a single dispatcher. Put a talk in the chosen
state with progress `waiting`, register the action, and run the dispatcher.
Confirm that:

- the action ran and produced its output;
- the talk's progress became `done`;
- the next dispatcher loop advanced the state.

Then configure a deliberately failing action and confirm that progress
becomes `failed` and the talk does not advance.

The tested example used `syncing`:

- a talk in `syncing` with progress `waiting` ran the action, wrote the
  marker through the output collection, and advanced to `done`;
- a failing action left the talk in `syncing` with progress `failed`.

### Caveats

- Neither the dispatcher nor a DRM reports the action's exit status to
  SReview. Always set progress from the action.
- Make the action idempotent; a retry can run it again.
- Use one dispatcher for this exercise. For multiple dispatchers, see
  [Configure multiple dispatchers without a DRM](../how-to/multiple-dispatchers.md).
- Use absolute paths in `state_actions` and quote them correctly.
- Do not change the state directly from the action. Set progress and let the
  dispatcher advance the state.
- Do not open media paths directly. Use the Files API described above.

## See also

- [Architecture and module map](architecture.md)
- [`sreview-dispatch`](../reference/cli/sreview-dispatch.md)
- [State machine](../reference/state-machine.md)
- [Database migrations](database-migrations.md)
- [Files and collections](../reference/files/index.md)
- [Internal API overview](internal-api/index.md#files-and-collections)
- [`SReview::Files::Factory`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3AFactory)
- [`SReview::Files::Collection::Base`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3ACollection%3A%3ABase)
- [`SReview::Files::Access::Base`](https://metacpan.org/pod/SReview%3A%3AFiles%3A%3AAccess%3A%3ABase)
- [`SReview::Talk`](https://metacpan.org/pod/SReview%3A%3ATalk)
- [Configure multiple dispatchers without a DRM](../how-to/multiple-dispatchers.md)
- [Set up a Grid Engine DRM](../how-to/gridengine-drm.md)
