# Reference

**Audience:** all SReview users.

This is the exhaustive lookup manual. It describes how SReview works and
documents its configuration options, commands, states, schedule formats,
storage backends, media stages, templates, notifications, deployment, and
operational procedures.

## Start here

| Page | Use it for |
|---|---|
| [Architecture and data model](concepts/architecture.md) | Runtime components, processing flow, database model, and file collections. |
| [Glossary](concepts/glossary.md) | Definitions of the core terms. |
| [State machine](state-machine.md) | Talk states, job progress, and transitions. |
| [Configuration overview](configuration/index.md) | How SReview finds and merges configuration. |
| [Command-line tools](cli/index.md) | Index of the `sreview-*` commands. |

## Schedule and storage

- [Schedule formats](schedule/index.md) — the import model and parser
  overview.
- [YAML schedule format](schedule/yaml.md) — the full SReview YAML schema.
- [Detection](detection/index.md) — filename parsing and matching recordings
  to talks.
- [Files and collections](files/index.md) — input, intermediate, output, and
  extra collections, plus access methods.

## Media and messaging

- [Media processing](media-processing/index.md) — cutting, previews,
  transcoding, and publishing.
- [Templates](templates/index.md) — template syntax and variables for
  credits, metadata, email, and commands.
- [Notifications](notifications/index.md) — review, final-review, and
  announcement delivery.

## Web interface

- [Web routes](web-ui/routes.md) — public, review, volunteer, and
  administration URLs.
- [Reviewing a talk](web-ui/review-workflow.md) — reviewer-facing corrections
  and decisions.
- [Review troubleshooting](web-ui/review-troubleshooting.md) — controller
  behaviour, conflict handling, and broken-talk recovery.
- [Volunteer workflow](web-ui/volunteer-workflow.md) — queue claiming and
  assignment.
- [Final review](web-ui/final-review.md) — release and unpublish decisions.
- [Authentication](web-ui/authentication.md) — sessions, user flags, and API
  keys.
- [Released metadata](web-ui/released-metadata.md) — the public JSON
  catalogue at `/released`.

## Deployment

- [Debian packages](deployment/debian-packages.md) — packaged components and
  services.
- [Reverse proxy](deployment/reverse-proxy.md) — TLS, static media, and proxy
  configuration.
- [Systemd services and cron](deployment/systemd.md) — units, dispatcher
  modes, and periodic commands.
- [Grid Engine](deployment/gridengine.md) — scheduler setup and `qsub` state
  actions.
- [Docker](deployment/docker.md) — Compose stack and service images.
- [Kubernetes and OpenShift](deployment/kubernetes.md) — kubequeue dispatch
  and cluster deployment.
- [Storage layouts](deployment/storage-layouts.md) — shared filesystems,
  object storage, and host requirements.
- [Storage sizing](deployment/storage-sizing.md) — workdir, intermediate, and
  output capacity, including the effect of `cleanup`.
- [Scaling and multiple hosts](deployment/scaling.md) — dispatcher, web,
  encoder, database, and storage capacity.

## Operations

- [Backup and restore](operations/backup-restore.md) — database, collections,
  configuration, and recovery order.
- [Upgrades and migrations](operations/upgrades.md) — schema changes and
  mixed-version hosts.
- [Monitoring and health checks](operations/monitoring.md) — service health,
  queue queries, and alerts.
- [Security](operations/security.md) — secrets, roles, public links, uploads,
  and hardening.
- [Disaster recovery](operations/disaster-recovery.md) — data-loss scenarios
  and recovery procedures.
- [Production examples](operations/production-examples.md) — starting
  configurations for small, medium, and large events.

## Database and generated references

- [Database access and common queries](database/index.md) — schema overview,
  tables, views, and operational SQL.
- [Database schema](database/schema.md) — columns, constraints, views, and
  functions.
- [Configuration option list](configuration/all-options.md) — generated list
  of every option and its default.

## Older pages

The previous [installation](../installation.md), [production](../production.md),
[components](../components.md), and [internal API](../internal-api.md) pages
remain available for material that has not yet been migrated.
