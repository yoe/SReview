# Configuration sources and precedence

**Audience:** system administrators who deploy SReview or change its
configuration.

SReview reads configuration from a Perl configuration file, optional
JSON-encoded environment variables, and built-in defaults. The
`sreview-config` command uses the same loader, so it can show the effective
value of any option and rewrite the configuration file.

## Configuration file discovery

When a script starts, `SReview::Config::Common::setup` chooses one
configuration file:

1. If `SREVIEW_WDIR` is set, use `$SREVIEW_WDIR/config.pm`.
2. Otherwise, if `./config.pm` exists in the current working directory,
   use it.
3. Otherwise, use `/etc/sreview/config.pm`.
4. If none of those files exists, use the built-in defaults.

`SREVIEW_WDIR` suppresses the later fallbacks. If it is set and
`$SREVIEW_WDIR/config.pm` does not exist, SReview uses defaults; it does
not try `./config.pm` or `/etc/sreview/config.pm`.

`sreview-config --config-file=FILE` uses `FILE` for that invocation and
bypasses the discovery above.

Only one configuration file is loaded per process. `setup` caches the
first configuration object, so a later call with a different file in the
same process has no effect. The configuration file itself is Perl and can
include another file, but SReview still loads one top-level configuration
file.

If no file is found and no `SREVIEW_*` variable is set, the loader prints
a warning and uses defaults. The warning is suppressed when any
`SREVIEW_*` variable is present, including `SREVIEW_WDIR`.

## Precedence

For an ordinary option, the effective value is chosen in this order:

1. `--set=KEY=VALUE` on `sreview-config` for the current invocation.
2. The `SREVIEW_<NAME>` environment variable.
3. The value in the configuration file.
4. The built-in default.

Some options have a computed value derived from environment variables.
`SReview::Config` checks the computed value first, so a computed value
takes precedence when it is defined. The
[configuration options](all-options.md) page marks these options
`(computed)`; they are `dbistring` and `s3_access_config`.

`--set` is a `sreview-config` feature. Other scripts do not accept it, so
their order is environment, configuration file, then default.

## Environment variables

An environment override is named `SREVIEW_` followed by the option name in
upper case. The value must be valid JSON:

```bash
SREVIEW_EVENT='"testevent"' sreview-config --get=event
SREVIEW_ANONREVIEWS=1 sreview-config --get=anonreviews
SREVIEW_OUTPUT_PROFILES='["webm","mp4"]' sreview-config --get=output_profiles
```

String values need their JSON quotes inside the shell quoting. A bare value
such as `SREVIEW_EVENT=testevent` is not valid JSON and the command exits
with an error before reading the configuration.

Two options have computed values built from dedicated environment
variables:

- `dbistring` is computed from `SREVIEW_DBICOMPONENTS` and one
  `SREVIEW_DBI_<COMPONENT>` variable for each component. For example:

    ```bash
    SREVIEW_DBICOMPONENTS='dbname host' \
    SREVIEW_DBI_DBNAME=sreview \
    SREVIEW_DBI_HOST=db.example.com \
    sreview-config --get=dbistring
    ```

- `s3_access_config` is computed from `SREVIEW_S3_DEFAULT_ACCESSKEY`,
  `SREVIEW_S3_DEFAULT_SECRETKEY`, `SREVIEW_S3_DEFAULT_SECURE`,
  `SREVIEW_S3_DEFAULT_HOST`, and `SREVIEW_S3_EXTRA_CONFIGS`. See the
  `s3_access_config` entry in the [configuration options](all-options.md)
  for the resulting structure.

Two other environment variables affect the loader rather than a
configuration option:

- `SREVIEW_WDIR` selects the configuration directory.
- `SREVIEW_VERBOSE`, when set to a nonzero value, prints a message when a
  value falls back to its default.

## The configuration file

The configuration file is a Perl script. `sreview-config --action=update`
writes it in the expected format: `use utf8;` followed by assignment
statements, with default values commented out. A small file looks like
this:

```perl
use utf8;

$event = 'testevent';
$schedule_format = 'penta';
$schedule_options = { url => 'https://example.org/schedule.xml' };
$anonreviews = 1;

1;
```

The file must end with `1;`. SReview loads it with Perl's `do`, so the final
expression must be true. Put assignments before the final `1;`; appending a
false value after it makes the loader reject the file.

Values use Perl syntax, so arrays and hashes use normal Perl references.
The generated file uses `Data::Dumper` formatting. It uses single-quoted
strings; use single quotes for values containing `@`, such as email
addresses, because a double-quoted Perl string would interpolate
`@example`:

```perl
$adminuser = 'admin@example.com';
```

!!! warning "The configuration file is executed"

    SReview loads the file with Perl's `do`, so anyone who can write the
    file can run code as the SReview user. Restrict write access to the
    SReview administrators.

Because the file is Perl, it can include another file with Perl syntax.
SReview still loads only one top-level configuration file, and `setup`
caches it for the lifetime of the process.

## Using sreview-config

| Option or action | Effect |
|---|---|
| `--get=KEY` | Print the effective value as JSON and exit. May be repeated. |
| `--set=KEY=VALUE` | Set a value for this invocation, after loading the file and before the action or `--get`. May be repeated. |
| `--config-file=FILE` | Use `FILE` instead of the discovered configuration file. |
| `--action=dump` | Print the full configuration file as it would be written. |
| `--action=update` | Rewrite the selected file, adding new options and incorporating `--set` values. Custom comments are lost. |
| `--action=initdb` | Initialize or upgrade the database, and create the configured `adminuser`/`adminpw` if both are set. Re-running it does not duplicate that user. Usually unnecessary, because `sreview-web` initializes and upgrades the database at startup. |
| `--help` | Show help. |

`--action` is required unless `--get` is used. If both `--get` and
`--action` are given, `--get` prints its values and the action is not run.

`--set` values are plain strings; they are not JSON-decoded. For example,
`--set=anonreviews=1 --get=anonreviews` prints `"1"`, not `1`. Use
`--set` for scalar text values. For arrays, hashes, and other JSON-typed
values, use an environment variable or edit the configuration file.

`--set` overrides environment and file values for non-computed options.
Computed options still take precedence; setting `dbistring` with `--set`
has no effect when `SREVIEW_DBICOMPONENTS` and its components are set.

!!! warning "Do not redirect dump to the active configuration file"

    `sreview-config --action=dump` reads the configuration before it
    writes output. A shell redirection such as
    `sreview-config --action=dump > /etc/sreview/config.pm` truncates the
    file before it is read, so SReview sees an empty file and writes
    defaults. Use `--action=update` to write the file.

## Examples

Read one effective value:

```bash
sreview-config --get=event
```

Apply a one-off environment override:

```bash
SREVIEW_EVENT='"testevent"' sreview-config --get=event
```

Use a specific configuration file:

```bash
sreview-config --config-file=/srv/sreview/config.pm --get=inputglob
```

Rewrite the active file and enable anonymous reviews:

```bash
sreview-config --set=anonreviews=1 --action=update
```

Inspect the configuration without writing it:

```bash
sreview-config --action=dump
```

## Troubleshooting

- **`Warning: could not find configuration file ... falling back to defaults`**:
  no configuration file was found. Check `SREVIEW_WDIR`, `./config.pm`, and
  `/etc/sreview/config.pm`. The loader suppresses this warning when any
  `SREVIEW_*` variable is set. `SREVIEW_VERBOSE=1` prints a separate message
  for each value that falls back to its default.
- **A value comes from somewhere unexpected**: environment variables
  override the file. Check `env | grep SREVIEW_` and use
  `sreview-config --get=KEY` to see the effective value.
- **`SREVIEW_WDIR` is set but the file is missing**: SReview uses
  defaults and does not fall back to `/etc/sreview/config.pm`. Create
  `$SREVIEW_WDIR/config.pm` or unset `SREVIEW_WDIR`.
- **An environment override fails with a JSON error**: environment values
  must be valid JSON. Put JSON quotes around strings.
- **`--set` did not change an array or hash option**: `--set` stores a
  string. Edit the configuration file or use a JSON environment variable.
- **Custom comments disappeared after `--action=update`**: `update`
  rewrites the whole file from the generated template. Keep custom notes
  outside the generated file.
- **A later call ignores a different configuration file**: `setup` caches
  the first configuration object in a process. Use a new process, or make
  `--config-file` the first load.

## See also

- [Configuration options](all-options.md)
- [Configuration API](../../developer/internal-api/config/index.md)
- [Dispatch and scheduling](dispatch-and-scheduling.md)
- [Cutting and audio](cutting-and-audio.md)
- [Paths and storage](paths-and-storage.md)
- [`sreview-config`](../cli/sreview-config.md)
- [Tutorial chapter 2: Set up a lab](../../tutorial/02-lab-setup.md)
- [Tutorial chapter 10: Running the system](../../tutorial/10-running-the-system.md)
- [Architecture and data model](../concepts/architecture.md)
