# Grid Engine

**Audience:** administrators who want SReview to submit media jobs to a
Distributed Resource Manager instead of running them directly.

SReview has no built-in Grid Engine API. It submits jobs by putting `qsub`
commands in `state_actions`. The same pattern works for Slurm, PBS, Torque,
and other schedulers with equivalent submission commands.

Using a scheduler is recommended for installations with more than a handful
of talks, because it separates short review jobs from long transcodes and
lets you add or remove workers without reconfiguring the dispatcher.

## Topology

A typical Grid Engine installation has:

- one master host running `gridengine-master`, `gridengine-exec`,
  `gridengine-client`, and `sreview-master`;
- one or more execution hosts running `gridengine-exec` and
  `sreview-encoder`;
- optionally one or more web hosts running `sreview-web`;
- a shared database;
- shared access to the input, intermediate, and output collections.

All hosts need fixed IP addresses, forward and reverse DNS that resolves to
those addresses, and working name resolution between hosts. Do not let the
FQDN resolve to `127.0.0.1` or `127.0.1.1`.

All execution hosts need `sreview-common`, `sreview-encoder`, and a
synchronized `/etc/sreview/config.pm`.

## Dispatcher mode

Run exactly one `sreview-dispatch` for the network and set:

```perl
$query_limit = 0;
```

The dispatcher submits the rendered `state_actions` command and does not run
media jobs itself.

The packaged `sreview-dispatch.service` already declares a hard requirement
on `gridengine-master.service`.

## Queue layout

The installation guide uses two queues:

| Queue | Work |
|---|---|
| `hiprio.q` | Short, interactive work: cutting, preview generation, notifications. |
| `lowprio.q` | Long work: transcoding, uploading. |

`hiprio.q` subordinates `lowprio.q`, so a high-priority job can suspend the
shortest-running low-priority job when all slots are busy.

## Grid Engine setup

The [Grid Engine DRM how-to](../../how-to/gridengine-drm.md) walks through a
two-host master-plus-worker installation with tested commands.

On the master host:

1. Install `gridengine-master` and `gridengine-client`. Wait until
   `gridengine-master.service` is active, then install `gridengine-exec`.
   Installing all three in one transaction can leave `act_qmaster` empty.
2. Add the master as a submit host with `qconf -as <master-fqdn>`. The
   package adds the master as an administrative host, but not as a submit
   host; `qsub` is denied until it is added.
3. Create the `smp` parallel environment with `qconf -ap smp`. Set its slot
   count to the total number of cores on all hosts.
4. Create the `@allhosts` host group with `qconf -ahgrp @allhosts` and add
   every execution host.
5. Create `lowprio.q` with `qconf -aq lowprio.q`:
   - `slots` set to the per-host core count;
   - `pe_list` set to `smp`;
   - `hostlist` set to `@allhosts`.
6. Create `hiprio.q` with `qconf -aq hiprio.q` using the same settings, plus
   `subordinate_list = slots=X(lowprio.q:0:sr)`, where `X` matches its
   `slots` value.

Add each additional execution host with `qconf -ae`, which opens an editor.
Set `hostname` to the host's FQDN. Do not pass the hostname as an argument:
in SGE 8.1.9, `qconf -ae <hostname>` treats the argument as a template name.
Then add it to `@allhosts` with `qconf -mhgrp @allhosts`.

If hosts have different core counts, set per-host slots:

```text
slots 8,[newbox.example.com=16],[oldthing.example.com=4]
```

To keep a host out of a queue, set its slots to `0` for that queue. Running
jobs are allowed to finish; no new jobs start there.

## Allow the sreview user

Grid Engine defaults `min_uid` and `min_gid` to `1000`. Debian creates
`sreview` as a system user, so job submission is rejected with
`your user id ... is lower than minimum user id 1000`.

Run `id -u sreview` and `id -g sreview`, then lower both values in
`qconf -mconf` to below those IDs, for example `100`. Use the smallest value
that admits `sreview`; lowering the floor also affects other system users.

Alternatively, give `sreview` a UID and GID above `1000` on every host and
keep Grid Engine's defaults. With shared NFS storage, the `sreview` UID and
GID must match on every host either way; NFS ownership is numeric, not
name-based. Changing the UID after data exists also requires updating file
ownership.

## Verifying Grid Engine

Check that every execution host is visible and active:

```bash
qhost
qstat -f
```

`qhost` lists each host with load and memory values. `qstat -f` lists the
queue instances on each host; a blank `states` column means the host is
active.

Submit a test job and watch it:

```bash
qsub -q lowprio.q sleep 100
qstat -q lowprio.q
```

The job should move from pending to running. After it finishes,
`qacct -j <jobid>` shows the execution host and exit status. Remove it early
with:

```bash
qdel <jobid>
```

## State actions

Configure each state you want handled through the scheduler:

```perl
$state_actions = {
    cutting => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N cut_<%== $talkid %> sreview-cut <%== $talkid %>',
    generating_previews => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N preview_<%== $talkid %> sreview-previews <%== $talkid %>',
    notification => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N notify_<%== $talkid %> sreview-notify <%== $talkid %>',
    transcoding => 'qsub -cwd -pe smp 1 -b y -V -q lowprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N transcode_<%== $talkid %> sreview-transcode <%== $talkid %>',
    uploading => 'qsub -cwd -pe smp 1 -b y -V -q lowprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N upload_<%== $talkid %> sreview-upload <%== $talkid %>',
};
```

The options used here:

| Option | Meaning |
|---|---|
| `-cwd` | Run in the dispatcher's working directory. |
| `-pe smp 1` | Request one slot from the `smp` parallel environment. |
| `-b y` | Treat the command as a binary. |
| `-V` | Export the submitting environment. |
| `-q` | Select the queue. |
| `-e`, `-o` | Write stderr and stdout below `script_output`. |
| `-N` | Set the job name shown by `qstat`. |

Include every state you want the scheduler to handle. A state absent from
`state_actions` is ignored by the dispatcher. For injection, submit
`sreview-inject-job` if you use the job helper.

For Slurm, PBS, or Torque, replace the `qsub` command with the equivalent
submission command while keeping the same state keys and template variables.

## Common failures

- **Jobs stay pending.** All slots are busy, the queue does not include the
  host, or the host group is incomplete.
- **`qsub: command not found`.** Install `gridengine-client` on the
  dispatcher host.
- **`your user id ... is lower than minimum user id 1000`.** Lower
  `min_uid` and `min_gid` in `qconf -mconf` to below the `sreview` UID and
  GID.
- **`host ... is neither submit nor admin host`.** Add the master with
  `qconf -as <master-fqdn>` and run `qconf` from that host.
- **`act_qmaster` is empty.** Install the master before the execution daemon,
  or write the master FQDN to
  `/var/lib/gridengine/default/common/act_qmaster` and restart qmaster.
- **Jobs fail immediately.** The execution host lacks `sreview-encoder`, the
  configuration is not synchronized, or the collections are not mounted.
- **`can't chdir to ...`.** `-cwd` uses the submitting directory. Run the
  dispatcher from a directory the `sreview` user can read, such as `/`, or
  remove `-cwd` from the state action.
- **DNS or hostname errors.** Ensure fixed addresses and working forward and
  reverse resolution for every host.
- **A stage never runs.** It has no `state_actions` entry, or the dispatcher
  is not the one handling that event.
- **Too many jobs run at once.** The queue or parallel-environment slot
  count is too high, or more than one dispatcher is submitting work.
- **Output files are missing.** Check the `-e` and `-o` directories and
  `script_output`.
- **The dispatcher will not start.** The packaged unit requires
  `gridengine-master.service`; run the dispatcher on the master host or
  provide that unit locally.

## See also

- [Set up a Grid Engine DRM](../../how-to/gridengine-drm.md)
- [Systemd services and cron](systemd.md)
- [Debian packages](debian-packages.md)
- [`sreview-dispatch`](../cli/sreview-dispatch.md)
- [State machine](../state-machine.md)
- [Configuration options](../configuration/all-options.md)
- [Single-host installation](../../how-to/install-single-host.md)
