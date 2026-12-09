# Reference

**Audience:** all SReview users.

This section is the exhaustive lookup manual. It will cover configuration, CLI tools, states and progress, schedule parsers, file collections, media processing, templates, notifications, deployment, operations, and the database.

Start with [Architecture and data model](concepts/architecture.md) for the
runtime components, processing flow, database model, and file collections.
The [glossary](concepts/glossary.md) defines the core terms.
[Files and collections](files/index.md) documents the
storage backends, relative paths, extra collections, and the input,
intermediate, and output layouts. [Schedule formats](schedule/index.md)
introduces the import model, with the full
[YAML schedule format](schedule/yaml.md) documented separately.
[Detection](detection/index.md) explains how recordings are discovered,
parsed, and matched to talks. [Media processing](media-processing/index.md)
covers cutting and the later stages that produce reviewable and final media.
[Templates](templates/index.md) describes the template syntax, variables, and
contexts used for credits, metadata, email, and commands.
[Notifications](notifications/index.md) covers review notifications,
announcements, final-review mail, and command actions. The
[released metadata](web-ui/released-metadata.md) page documents the public
JSON catalogue at `/released`. [Web routes](web-ui/routes.md) lists the public,
review, volunteer, and administration URLs. [Reviewing a
talk](web-ui/review-workflow.md) is the short guide for reviewers;
[review troubleshooting](web-ui/review-troubleshooting.md) covers the
controller details and broken-talk recovery for administrators.
[Volunteer workflow](web-ui/volunteer-workflow.md) explains automatic review
queue claiming. [Final review](web-ui/final-review.md) documents the release
and unpublish decisions. [Authentication](web-ui/authentication.md) covers
sessions, user flags, and API keys. [Debian
packages](deployment/debian-packages.md) describes the packaged components
and services; [reverse proxy](deployment/reverse-proxy.md) covers TLS, static
media, and proxy configuration. [Systemd services and
cron](deployment/systemd.md) documents the units, dispatcher modes, and
periodic commands. [Grid Engine](deployment/gridengine.md) covers scheduler
setup and `qsub` state actions. [Docker](deployment/docker.md) documents the
Compose stack and packaged service images. [Kubernetes and
OpenShift](deployment/kubernetes.md) covers kubequeue dispatch.
[Storage layouts](deployment/storage-layouts.md) covers shared filesystems,
object storage, and host requirements. [Storage
sizing](deployment/storage-sizing.md) covers workdir, intermediate, and
output capacity, including the effect of `cleanup`. [Scaling and multiple
hosts](deployment/scaling.md) covers dispatcher, web, encoder, database, and
storage capacity. [Backup and restore](operations/backup-restore.md) covers
the database, collections, configuration, and recovery order. [Upgrades and
migrations](operations/upgrades.md) covers schema changes and mixed-version
hosts. [Monitoring and health checks](operations/monitoring.md) covers
service health, queue queries, and alerts. [Security](operations/security.md)
covers secrets, roles, public links, uploads, and hardening. [Disaster
recovery](operations/disaster-recovery.md) covers data-loss scenarios and
recovery procedures. [Production
examples](operations/production-examples.md) gives starting configurations
for small, medium, and large events. [Database access and common
queries](database/index.md) covers the schema, tables, views, and operational
SQL. The [database schema](database/schema.md) reference lists columns,
constraints, views, and functions.

The [configuration overview](configuration/index.md) explains how SReview
finds and merges configuration; the generated [configuration option
list](configuration/all-options.md) lists every option. The
[command-line tools](cli/index.md) are documented separately. The
[state machine reference](state-machine.md) describes talk and job states.

The reference is being built in later phases. Until then, the existing
[installation](../installation.md), [production](../production.md),
[components](../components.md), and [internal API](../internal-api.md) pages
contain additional technical material.
