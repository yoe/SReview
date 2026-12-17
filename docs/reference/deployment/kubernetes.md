# Kubernetes and OpenShift

**Audience:** administrators who want `sreview-dispatch` to create Kubernetes
jobs instead of running media commands locally.

!!! warning "Kubernetes dispatch is not fully supported"

    This deployment method has been used in production, but the results were
    less than satisfactory. It is somewhat outdated and not currently
    guaranteed to work. The external kubequeue controller also works, but it
    is not supported.

SReview does not ship a Kubernetes operator. The repository contains a Helm
chart and an OpenShift template, but neither has been tested recently. The
dispatcher can
create an object in the Kubernetes control plane for each job that needs to
run. An external queue controller such as kubequeue can limit how many jobs
run at once, but it is not part of SReview.

OpenShift uses the Kubernetes API, so the same design applies, subject to its
RBAC and security-context rules.

## Components

| Component | Role |
|---|---|
| `master-kube` image | `sreview-dispatch`, `kubectl`, `run-kube`, and `/etc/sreview/config.pm`. |
| `encoder` image | Runs the media command in each worker pod. |
| Kubernetes Secret | Supplies the database connection string. |

The dispatch pod needs access to the Kubernetes API and the database. Worker
pods need the encoder image, the database, and the media collections.

## Dispatch image

`dockerfiles/master-kube/Dockerfile` builds on the `master` image and adds:

- `kubectl`;
- `run-kube`;
- `config.pm`;
- JSON and YAML Perl modules.

The image does not copy a `/opt/sreview/template.ep` file. Mount or add the
template you want `run-kube` to use.

## run-kube

`run-kube` takes a task name and a talk ID:

```text
run-kube <task> <talkid>
```

It:

1. loads the talk and the SReview configuration;
2. chooses the encoder image from `SREVIEW_ENCODER_IMAGE`, defaulting to the
   Salsa registry encoder image;
3. builds a unique job suffix from the talk ID and the current time;
4. exports every non-default configuration value as a `SREVIEW_*`
   environment variable;
5. adds `SREVIEW_DBISTRING` from the secret named by `SREVIEWSECRET_NAME`;
6. renders `/opt/sreview/template.ep`;
7. applies the result with `kubectl apply -f -`.

The template decides which Kubernetes object is created. The repository
contains examples for creating a Job directly and for creating an entry for
an external queue controller.

## State actions

The shipped `dockerfiles/master-kube/config.pm` uses:

```perl
$state_actions = {
    announcing          => 'run-kube announce <%== $talkid %>',
    notify_final        => 'run-kube notify_final <%== $talkid %>',
    cutting             => 'run-kube cut <%== $talkid %>',
    generating_previews => 'run-kube previews <%== $talkid %>',
    notification        => 'run-kube notify <%== $talkid %>',
    transcoding         => 'run-kube transcode <%== $talkid %>',
    uploading           => 'run-kube upload <%== $talkid %>',
    injecting           => 'run-kube inject-job <%== $talkid %>',
    remove              => 'run-kube remove <%== $talkid %>',
};
```

`run-kube` maps `notify_final` to `sreview-notify ... notify_final`.

## Configuration propagation

`run-kube` exports all non-default configuration values as `SREVIEW_*`
environment variables. The worker therefore sees the same event, paths,
profiles, templates, and state actions that the dispatcher has configured,
except for values supplied through the secret.

Keep the dispatch and worker configuration consistent for everything that
affects output: collections, profiles, templates, and the database.

The database connection comes from the Kubernetes Secret referenced by
`SREVIEWSECRET_NAME`:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: sreview
stringData:
  SREVIEW_DBISTRING: "dbi:Pg:dbname=sreview;host=postgres.example.org"
```

Set `SREVIEWSECRET_NAME` in the dispatch deployment.

## Job creation and concurrency

Without an external queue controller, `run-kube` creates a Job object for
each state action and returns without waiting for it. SReview has no built-in
concurrency limit in this mode; Kubernetes resource quotas and the scheduler
decide how many jobs actually run. This is workable when the event has only a
small number of talks.

An external controller can serialise jobs through a queue. kubequeue was used
for this, but it is not maintained or supported by the SReview project. Do
not rely on the example queue configuration as a supported interface.

## Storage

Pods do not inherit the dispatcher's filesystem. The worker containers need:

- read access to the input collection;
- read/write access to the intermediate collection;
- write access to the output collection;
- local scratch space for `workdir`.

Use persistent volume claims, a shared NFS mount, or an object-store
collection. The relative names must match the dispatcher's configuration, or
workers cannot find the files it recorded.

## OpenShift

OpenShift exposes the Kubernetes API, but:

- the dispatch service account needs permission to create Jobs and any object
  your template uses;
- `kubectl` must be able to authenticate with the cluster, or the image must
  be adapted to use `oc`;
- security context constraints may block the encoder image's user or volumes;
- routes and TLS termination are configured outside SReview.

The SReview configuration model is unchanged.

## Helm and OpenShift templates

The repository contains `helm/sreview`, a Helm chart that deploys the web,
master, and encoder components together with PostgreSQL and an S3-compatible
object store. It has not been tested in a while; review `values.yaml`, the
chart dependencies, and the image versions before using it.

`openshift/sreview.yaml` is an OpenShift v3 template. Its README says it was
tested on minishift, not in production. Treat both as starting points and
verify them in your environment.

## Common failures

- **The dispatcher cannot create objects.** Check the service account,
  kubeconfig, and RBAC permissions.
- **Jobs are not created.** Check the rendered template and the
  `kubectl apply` output.
- **Too many jobs run at once.** There is no built-in concurrency limit
  without an external queue controller. Use cluster quotas or an external
  controller.
- **Workers cannot read media.** Mount the collections into the worker pods
  and keep the relative names consistent.
- **The wrong image runs.** Set `SREVIEW_ENCODER_IMAGE`.
- **The database connection is missing.** Create the secret and set
  `SREVIEWSECRET_NAME`.
- **`/opt/sreview/template.ep` is missing.** Add the template to the image or
  mount it.
- **OpenShift rejects the pod.** Check security context constraints, volumes,
  and the service account.

## See also

- [Docker](docker.md)
- [Grid Engine](gridengine.md)
- [Systemd services and cron](systemd.md)
- [Storage layouts](storage-layouts.md)
- [Configuration options](../configuration/all-options.md)
