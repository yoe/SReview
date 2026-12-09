# Set up a Grid Engine DRM

**Goal:** make SReview submit media jobs to a two-host Grid Engine cluster.

**Audience:** Debian system administrators.

## When to use this

Use this when SReview should separate short review jobs from long transcodes,
or when you want to add workers without running another dispatcher. One
dispatcher submits work for the whole installation; Grid Engine decides which
host runs it.

The example uses two hosts:

| Host | Role |
|---|---|
| `sreview-master.example.org` | Grid Engine master, execution daemon, `sreview-dispatch`, web interface |
| `sreview-worker.example.org` | Grid Engine execution daemon, `sreview-encoder` |

All hosts share PostgreSQL, the input collection, the intermediate and output
collections, and `/etc/sreview/config.pm`. For a shared NFS layout, see
[Configure shared NFS storage](nfs-storage.md). For a single host without a
scheduler, see [Configure systemd services and cron](systemd-cron.md).

## Prerequisites

- SReview installed from Debian packages on both hosts. The worker needs
  `sreview-common` and `sreview-encoder`; the master needs the master and web
  packages.
- Fixed IP addresses and consistent forward and reverse name resolution on
  every host. `hostname -f` must return the FQDN that the other host resolves,
  and that FQDN must not resolve to `127.0.0.1` or `127.0.1.1`.
- Shared PostgreSQL, input, intermediate, and output storage.
- Root or sudo access on both hosts.
- The `sreview` user on both hosts.

## Steps

### 1. Prepare hostnames and connectivity

This example uses `sreview-master.example.org` at `10.0.0.10` and
`sreview-worker.example.org` at `10.0.0.11`. Replace these values with your
own.

On both hosts, set the short hostname and add both hosts to `/etc/hosts`:

```bash
sudo hostnamectl set-hostname sreview-master   # worker: sreview-worker
sudo tee /etc/hosts >/dev/null <<'EOF'
127.0.0.1 localhost
::1 localhost ip6-localhost ip6-loopback
ff02::1 ip6-allnodes
ff02::2 ip6-allrouters

10.0.0.10 sreview-master.example.org sreview-master
10.0.0.11 sreview-worker.example.org sreview-worker
EOF
```

On the worker, use `sreview-worker` for the hostname and keep the same
`/etc/hosts` entries.

Verify the forward and reverse lookups on both hosts:

```bash
hostname -f
getent hosts sreview-master.example.org
getent hosts sreview-worker.example.org
getent hosts 10.0.0.10
getent hosts 10.0.0.11
```

Each hostname lookup must return its fixed address, and each address lookup
must return the matching FQDN. Test connectivity in both directions with
`ping` before continuing.

### 2. Install the Grid Engine master

On the master, install the master and client packages first, then the
execution daemon. This order lets qmaster create `act_qmaster` before the
execution package runs:

```bash
sudo apt update
sudo apt install -y gridengine-master gridengine-client
systemctl is-active gridengine-master
sudo apt install -y gridengine-exec
systemctl is-active gridengine-exec
```

Check the master name and administrative access:

```bash
cat /var/lib/gridengine/default/common/act_qmaster
qconf -sh
```

The file should contain `sreview-master.example.org`, and `qconf -sh` should
list the master as an administrative host. If `act_qmaster` is empty, write
the FQDN and restart qmaster:

```bash
echo sreview-master.example.org | \
  sudo tee /var/lib/gridengine/default/common/act_qmaster
sudo systemctl restart gridengine-master
```

Add the master as a submit host:

```bash
sudo qconf -as sreview-master.example.org
qconf -ss
```

Without this step, `qsub` and `qconf` run on the master are denied because the
host is neither a submit host nor an administrative host.

### 3. Add the worker execution host

Add the worker on the master **before** installing `gridengine-exec` on the
worker. The command opens an editor:

```bash
sudo qconf -ae
```

Change the `hostname` line from `hostname template` to:

```text
hostname sreview-worker.example.org
```

Save and exit. Check that both execution hosts are known:

```bash
qconf -sel
```

The master appears because `gridengine-exec` is installed there. The worker
appears after this step even though its daemon is not running yet.

### 4. Install the execution daemon on the worker

Preseed the master FQDN before installing `gridengine-exec`:

```bash
sudo debconf-set-selections <<'EOF'
gridengine-common shared/gridengineconfig boolean true
gridengine-common shared/gridenginecell string default
gridengine-common shared/gridenginemaster string sreview-master.example.org
EOF
sudo apt install -y gridengine-exec
```

Check the configuration and service:

```bash
cat /var/lib/gridengine/default/common/act_qmaster
systemctl is-active gridengine-exec
```

The file must contain `sreview-master.example.org`. If it is empty, write the
FQDN and restart the daemon:

```bash
echo sreview-master.example.org | \
  sudo tee /var/lib/gridengine/default/common/act_qmaster
sudo systemctl restart gridengine-exec
```

From the master, both hosts should now appear:

```bash
qhost
```

### 5. Create the queues

On the master, create the host group and parallel environment:

```bash
sudo qconf -ahgrp @allhosts
```

Set `hostlist` to both FQDNs:

```text
hostlist sreview-master.example.org sreview-worker.example.org
```

```bash
sudo qconf -ap smp
```

Set `slots` to the total number of cores across all execution hosts. Keep
`allocation_rule` set to `$pe_slots`.

Create the long-running queue:

```bash
sudo qconf -aq lowprio.q
```

Set:

- `slots` to the number of cores on each host;
- `pe_list` to `smp`;
- `hostlist` to `@allhosts`.

Create the short-job queue:

```bash
sudo qconf -aq hiprio.q
```

Use the same `slots`, `pe_list`, and `hostlist` values, and set:

```text
subordinate_list slots=4(lowprio.q:0:sr)
```

Use the same number for `slots=` as in the `slots` field.

### 6. Allow the sreview user to submit

Grid Engine defaults `min_uid` and `min_gid` to `1000`. The Debian `sreview`
user is a system user, so its jobs are rejected with:

```text
job rejected: your user id ... is lower than minimum user id 1000
```

Check the values:

```bash
id -u sreview
id -g sreview
sudo qconf -sconf | grep -E '^min_(uid|gid)'
```

Lower both to a value below the `sreview` UID and GID, for example `100`:

```bash
sudo qconf -mconf
```

Set:

```text
min_uid 100
min_gid 100
```

This also allows other system users in that range to submit. Use the smallest
value that admits `sreview` on your hosts.

Alternatively, give `sreview` a UID and GID above `1000` on every host and
leave Grid Engine's defaults unchanged. If the hosts share NFS storage, the
`sreview` UID and GID must be identical on every host either way: NFS records
numeric ownership, not user names. Changing the UID after files exist also
requires updating ownership of the SReview directories.

## Verify the cluster

On the master, check the execution hosts and queue instances:

```bash
qhost
qstat -f
```

`qhost` lists both hosts with load and memory values. `qstat -f` lists
`hiprio.q` and `lowprio.q` on both hosts. A blank `states` column means the
host is active; look for `u`, `au`, or `d` if a host is not usable.

Submit one job to each host as the `sreview` user:

```bash
sudo -u sreview qsub -q lowprio.q@sreview-master.example.org -b y sleep 10
sudo -u sreview qsub -q lowprio.q@sreview-worker.example.org -b y sleep 10
qstat
```

Both jobs should run. After they finish, confirm the host and exit status:

```bash
sudo qacct -j <jobid>
```

The output should show the expected `hostname` and `exit_status 0`.

## Configure the SReview dispatcher

On the master, edit `/etc/sreview/config.pm` and set:

```perl
$query_limit = 0;
$state_actions = {
    cutting => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N cut_<%== $talkid %> sreview-cut <%== $talkid %>',
    generating_previews => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N preview_<%== $talkid %> sreview-previews <%== $talkid %>',
    notification => 'qsub -cwd -pe smp 1 -b y -V -q hiprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N notify_<%== $talkid %> sreview-notify <%== $talkid %>',
    transcoding => 'qsub -cwd -pe smp 1 -b y -V -q lowprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N transcode_<%== $talkid %> sreview-transcode <%== $talkid %>',
    uploading => 'qsub -cwd -pe smp 1 -b y -V -q lowprio.q -e <%== $output_dir %> -o <%== $output_dir %> -N upload_<%== $talkid %> sreview-upload <%== $talkid %>',
};
```

`query_limit=0` means the dispatcher submits jobs and does not run them
itself. Ensure the `script_output` directory exists on shared storage and is
writable by `sreview` on every execution host.

Restart the dispatcher:

```bash
sudo systemctl restart sreview-dispatch
```

## Verify dispatcher submission

Watch the dispatcher log:

```bash
sudo journalctl -u sreview-dispatch -f
```

When a talk enters a mapped state, the dispatcher should print
`Starting job ...` and Grid Engine should report that the job was submitted.
Confirm it with:

```bash
qstat
sudo qacct -j <jobid>
```

If no job appears, check `event`, `state_actions`, and that the talk is at
progress `waiting`.

## Roll back

Stop the dispatcher and remove the queue configuration in dependency order:

```bash
sudo systemctl stop sreview-dispatch
sudo qconf -dq hiprio.q
sudo qconf -dq lowprio.q
sudo qconf -dp smp
sudo qconf -dhgrp @allhosts
sudo qconf -de sreview-worker.example.org
```

Restore `/etc/sreview/config.pm` to the no-scheduler mode: remove the
`state_actions` override, set `$query_limit = 1`, and restart
`sreview-dispatch`.

On the worker, stop and remove the execution daemon:

```bash
sudo systemctl disable --now gridengine-exec
sudo apt remove gridengine-exec
```

On the master, stop the services before removing the packages:

```bash
sudo systemctl disable --now sreview-dispatch
sudo systemctl disable --now gridengine-exec gridengine-master
sudo apt remove gridengine-master gridengine-exec gridengine-client
```

Removing `gridengine-master` also breaks the packaged `sreview-dispatch` unit,
which requires `gridengine-master.service`. Remove the packages only when
decommissioning the installation.

## Notes

- Run exactly one dispatcher for the whole network and keep `query_limit=0`.
  More than one dispatcher can claim and submit the same talk.
- `qconf -ae` takes an optional template name, not a hostname. Set `hostname`
  in the editor, or use `qconf -Ae <file>`.
- The master must be in the submit host list, not only the administrative
  host list, before `qsub` works there.
- Grid Engine's default `min_uid` and `min_gid` of `1000` reject the Debian
  `sreview` user. Lower both to a value below the `sreview` UID and GID.
- Installing the master, execution daemon, and client in one `apt` transaction
  can leave an empty `act_qmaster`. Installing the master and client first,
  then the execution daemon, avoids the race. Preseeding
  `shared/gridenginemaster` on execution-only hosts is required so their
  `act_qmaster` points at the master.
- The dispatcher does not check the exit status of submitted jobs. A failed
  job can remain `scheduled` or `running`; monitor `qstat`, `qacct`, and the
  talk state.
- `-cwd` starts the job in the dispatcher's working directory. The packaged
  service uses `/`; if you run the dispatcher by hand from a home directory
  that `sreview` cannot read, jobs fail with `can't chdir to ...`.
- Tested on Debian 13 with SReview 0.11.1-1 and Grid Engine 8.1.9+dfsg-13.1
  on two QEMU VMs (`ge-master.example.test` and `ge-exec.example.test`).
  Both hosts appeared in `qhost` and `qstat -f`; jobs submitted as `sreview`
  ran on each host with `exit_status 0`; and the dispatcher submitted a test
  job to the worker. Full media processing through Grid Engine was not part
  of this test.

## Related

- [Grid Engine reference](../reference/deployment/gridengine.md)
- [Dispatch and scheduling configuration](../reference/configuration/dispatch-and-scheduling.md)
- [Configure systemd services and cron](systemd-cron.md)
- [Install on a single host](install-single-host.md)
- [Systemd services and cron reference](../reference/deployment/systemd.md)
