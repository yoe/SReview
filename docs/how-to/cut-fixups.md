# Apply a custom cut fixup

**Goal:** run a custom command on the main cut file before previews and
transcoding.

**Audience:** system administrators.

## When to use this

Use this when the cut needs a check or transformation that SReview does not
provide. Examples include validating a recording, adjusting the video or audio
with an external tool, or recording diagnostic information about the cut.

A fixup runs after `sreview-cut` has written the main cut, including audio
normalization, and before it generates credit previews and marks the cut done.
It runs once per cut, not once per preview or transcode.

## Prerequisites

- A working cut pipeline.
- An executable that the `sreview` user can run.
- The command is prepared to receive the main cut filename as its final
  argument.
- Permission to edit `/etc/sreview/config.pm` and re-cut the talk.

## Steps

### 1. Create the fixup command

A fixup receives the path of the main cut file as its last argument. The
command runs without a shell, so prepare it as an executable or as a program
with explicit arguments.

For a test marker, create `/usr/local/bin/test-fixup`:

```sh
#!/bin/sh
printf '%s\n' "$1" > /tmp/fixup-marker
```

Make it executable:

```bash
sudo chmod +x /usr/local/bin/test-fixup
```

A real fixup might run `ffmpeg`, a validation script, or another tool. Make
sure it exits non-zero when it cannot complete its work.

### 2. Configure the fixup

Edit `/etc/sreview/config.pm`:

```perl
$cut_fixups = [
    ['/usr/local/bin/test-fixup'],
];
```

Each entry is an array: the command followed by its arguments. SReview appends
the main cut filename after those arguments and runs the result without a
shell. Multiple entries run in order.

For a command with options:

```perl
$cut_fixups = [
    ['/usr/local/bin/check-cut', '--strict'],
    ['/usr/local/bin/fix-audio'],
];
```

### 3. Re-cut the talk

Set the talk back to `cutting` through the overview, or run the command
directly:

```bash
sudo -u sreview sreview-cut 1
```

The fixup runs after the main cut is written and before the credit previews
are generated.

## Verify

Check that the fixup ran and received the expected file. For the marker
example:

```bash
cat /tmp/fixup-marker
```

The content should be the path of the talk's `main.mkv` in the intermediate
collection.

Check the cut log for the fixup failure message, if any, and confirm that the
cut completed:

```bash
sudo -u postgres psql -d sreview -c \
  "select id, state, progress from talks where id = 1;"
```

A successful cut leaves progress at `done`. The state changes only when the
dispatcher advances it.

For a real fixup, also inspect the resulting `main.mkv` with `ffprobe` and
review the preview before publishing.

## Roll back

Remove the fixup entry from `cut_fixups` and re-cut the talk. If the fixup
modified `main.mkv`, re-cutting restores the cut from the raw recording before
applying the remaining fixups.

If the fixup changed the audio or video properties, check that the credit
templates and `input_profile` still match the new cut, then review and
transcode the talk again.

## Notes

- The main cut filename is appended as the final argument. Do not include it
  in the configured command array.
- Commands run without a shell. Use an executable or pass every argument
  explicitly; shell syntax such as pipes, globs, and redirection is not
  interpreted.
- Fixups run in array order. A non-zero exit status aborts the cut with
  `fixup command failed: <status>`.
- The fixup runs after audio normalization and after the main cut is written,
  but before credit previews and before the talk is marked done.
- It applies to the main cut only, not to the pre or post fragments.
- For a remote intermediate collection, the fixup receives the local cut file
  before it is uploaded.
- A failing fixup leaves the talk in `cutting` with progress `running`; correct
  the command and re-cut the talk.
- The test used a marker script; a failing command aborted the cut.
- Tested on Debian 13 with SReview 0.12.0-1 and Media::Convert 1.6.1-2~1.

## Related

- [Cutting and audio configuration](../reference/configuration/cutting-and-audio.md#cut-fixups)
- [Cutting](../reference/media-processing/cutting.md)
- [`sreview-cut`](../reference/cli/sreview-cut.md)
- [Configure opening and closing credits](opening-closing-credits.md)
- [Tutorial chapter 6: Cutting and previews](../tutorial/06-cutting-previews.md)
