# Documentation style guide

!!! note "Meant for agents"
    This guide is written in a style meant for automated documentation
    agents. Humans should try to follow the relevant style parts of the
    documentation where possible, but no harm done if you don't :)

This guide applies to the Markdown under `docs/`, the POD that is rendered
into the documentation, and issue text that supports the documentation. It
combines the page-style and example-character rules with the conventions for
admonitions, known defects, planned improvements, and POD.

The goal is documentation that is accurate, consistent, and useful to the
reader. A polished example that describes behaviour the software does not
have is worse than no example.

## 1. Writing principles

- Document what the code does today. Do not present intended, planned, or
  wished-for behaviour as current behaviour.
- Test every command, configuration snippet, and output that the
  documentation presents as a working example. Label anything unverified.
- Prefer concrete paths, commands, configuration keys, and outputs over
  general descriptions.
- Keep accuracy ahead of narrative. If the real workflow is awkward, document
  the awkwardness.
- Do not use “simply”, “just”, or “obviously”.
- Avoid unsupported absolutes such as “always” and “never” when behaviour is
  conditional. State the condition.
- Use role terms for audiences: speaker, system administrator, event
  organiser, volunteer reviewer, developer.
- Use the named example characters only inside example scenarios, under the
  rules in [Example characters](#5-example-characters).
- Expand an abbreviation on first use in each page or chapter. Write
  **Distributed Resource Manager (DRM)** the first time the SReview scheduler
  is meant; do not use bare “DRM” where the scheduler is meant, because readers
  may assume “Digital Rights Management”.
- Do not duplicate the same explanation in a paragraph and in the admonition
  that follows it. Merge overlapping statements.

## 2. Page structure and voice

- Use one level-one heading per page.
- Use sentence case for headings.
- Use imperative mood for steps and instructions.
- Where it prevents confusion, start a page with a short audience line using a
  role:

    ```text
    **Audience:** system administrators preparing a production deployment.
    ```

- Do not add an audience line to every reference page. Use it where it
  clarifies prerequisites.
- Use role names without a distribution qualifier. Write “system
  administrator”, not “Debian system administrator”.
- Keep prerequisites separate from the narrative.
- Task-oriented pages normally use this order: when to use, prerequisites,
  steps, verify, roll back, notes, related.
- Reference pages normally lead with the behaviour or option, then the
  values, failure modes, and related pages.
- Avoid generic overview pages such as the tutorial's “What is SReview?”
  chapter growing into a bug list. They may gloss over broken edge cases and
  should not carry bug admonitions or `BUGS` references.

## 3. Formatting and terminology

- **Bold** marks interface labels and emphasis.
- `Monospace` marks literal text: commands, options, paths, filenames,
  configuration keys, values, and state names.
- Shell examples show commands without a prompt and use `sudo` explicitly
  where root is required.
- The generated command-line reference is the exception: it uses bold for
  options and italics for placeholders.
- Use tables for option lists, state transitions, and other repeated
  structures.
- Use descriptive link text. Prefer relative links between documentation
  pages, and link to a specific section when that is what the reader needs.
- Link to a specific issue, not the issue list, in committed documentation.
- Do not hand-edit a page that says it was generated. Change the source POD or
  OpenAPI data and regenerate the page.

## 4. Example scenarios and continuity

Use a single consistent sample event across the tutorial and how-to examples:

- one event;
- one or two rooms;
- a small schedule with a few talks;
- at least one speaker who reviews their own talk;
- at least one volunteer reviewer;
- one deliberately imperfect recording for the correction workflow;
- one broken or missing recording for troubleshooting.

Use the example characters consistently inside that scenario:

- Otto owns the event and the schedule.
- Anne runs the installation.
- Sammy speaks at the event.
- Vera reviews talks, including one of Sammy's if appropriate.
- Dana uses the API or extends the system after the event.

## 5. Example characters

The named characters make example scenarios easier to follow. They are
documentation devices, not fictional case studies that replace real evidence.
Every command, screenshot, and example must still be tested against the real
system.

Keep the set small and stable. Five characters cover the roles needed for
consistent scenarios.

| Example character | Role shown in examples | Example scenarios |
|---|---|---|
| **Sammy** | Speaker | Reviewing their own talk after a notification |
| **Anne** | System administrator | Installing, operating, securing, backing up, and upgrading SReview |
| **Otto** | Event organiser | Importing a schedule, managing rooms and talks, handling reviews |
| **Vera** | Volunteer reviewer | Working through assigned talks, correcting recordings, handing off |
| **Dana** | Developer/integrator | Setting up development, using the API, extending SReview, releasing |

### Why these five

- **Sammy** and **Vera** are both reviewers, but their contexts differ. Sammy
  reviews their own talk after a notification; Vera works through assigned
  talks in a queue and needs locking, handoff, and batch-review guidance.
- **Anne** and **Otto** are both operators, but Anne owns the installation,
  storage, security, and recovery, while Otto owns the event, schedule, rooms,
  and review process.
- **Dana** covers developers and API integrators. Keeping those as separate
  personas would add names without changing the documentation needs enough to
  justify them.
- There is no separate attendee/viewer persona. People who only watch published
  videos do not use the SReview workflow and are outside this documentation
  set.
- There is no separate tester persona. Example scenarios can be reused in
  acceptance testing.

If a future scenario needs a role that none of these characters can represent,
add one only after reviewing the list with the user.

### Sammy — speaker

**Example context:** Sammy submitted a talk and received a review link. Sammy
may be technical or not, may have recorded from home or at a conference, and
usually wants to review one recording quickly.

**Example goals:** Check that the recording starts and ends correctly, fix
obvious audio or boundary problems, approve the talk, or report a problem
clearly.

**Assumed knowledge in the example:** Comfortable with a browser and video
playback. Not assumed to know SReview states, video codecs, shell commands, or
server administration.

**Used in examples about:** TL;DR, the review chapters of the tutorial, and
how-to guides about reviewing and notifications.

**What the example should demonstrate:** Clear review links, what each
approval option does, how to correct start/end and audio, how to report broken
recordings, and what happens after approval.

**Avoid in these examples:** Assuming shell access, explaining internal states
before the reader needs them, or using video-engineering jargon without
definition.

### Anne — system administrator

**Example context:** Anne installs and maintains SReview on one or more hosts.
Anne manages the database, web server, storage, scheduler or DRM, backups,
upgrades, and security.

**Example goals:** Deploy reliably, keep the system running, diagnose failures,
recover data, and understand the impact of configuration changes.

**Assumed knowledge in the example:** Linux, services, databases, networking,
and storage. May know video tooling, but should not be assumed to know SReview
internals.

**Used in examples about:** Reference deployment and operations, and how-to
installation, security, backup, and upgrade guides.

**What the example should demonstrate:** Exact configuration keys, defaults,
file layouts, service and cron setup, DRM examples, upgrade and migration
steps, monitoring, backup/restore, and failure recovery.

**Avoid in these examples:** Hand-waving permissions, security, or external
integrations; presenting untested infrastructure steps as guaranteed.

### Otto — event organiser

**Example context:** Otto runs a conference or event. Otto manages the
schedule, rooms, tracks, speakers, reviewers, notifications, and the review
queue.

**Example goals:** Import the schedule, make sure recordings match talks, get
reviews completed, handle broken talks, and publish videos.

**Assumed knowledge in the example:** Conference operations and scheduling.
Not assumed to be a system administrator or developer.

**Used in examples about:** TL;DR, tutorial schedule and administration
chapters, and how-to guides for schedule import, notifications, and event
operations.

**What the example should demonstrate:** Schedule formats, stable IDs and
slugs, room mapping, review assignment, notification behaviour, broken-talk
handling, and an overview of the pipeline.

**Avoid in these examples:** Assuming DRM, database, or API knowledge;
confusing talk state with job progress; hiding operational prerequisites.

### Vera — volunteer reviewer

**Example context:** Vera is not the speaker. Vera reviews talks assigned to
them, often in a batch, and may be helping the event team.

**Example goals:** Work through assigned talks, correct recordings, flag
problems, and hand work back without losing track.

**Assumed knowledge in the example:** Comfortable with a browser. Vera learns
the review interface from the documentation and may not know the recording
setup.

**Used in examples about:** Tutorial review chapters, how-to guides for
volunteer and anonymous review, and the web UI reference.

**What the example should demonstrate:** How to find assigned talks, how
locking works, what each correction does, how to flag a broken talk, and how
to finish or hand off a review.

**Avoid in these examples:** Speaker-only assumptions, email-only workflows,
and unexplained review-state language.

### Dana — developer/integrator

**Example context:** Dana contributes code, builds an integration against the
REST API, adds a file backend or schedule parser, or maintains a release.

**Example goals:** Set up a development environment, run tests, use the API
correctly, extend SReview safely, and understand what is stable.

**Assumed knowledge in the example:** Perl, web applications, databases, and
APIs. Not assumed to know SReview's architecture or internal conventions.

**Used in examples about:** Developer manual, reference API/files/schedule
chapters, and how-to API integration guides.

**What the example should demonstrate:** Architecture, object model, REST API
authentication and schemas, internal APIs, database migrations, testing,
extension recipes.

**Avoid in these examples:** Presenting undocumented internals as stable,
inventing method signatures, and showing untested code samples.

### Rules for using example characters

Use example characters only in example scenarios where a named person makes
the narrative concrete: the TL;DR, the tutorial, how-to guides, and sample
data or screenshots. Use role terms in audience statements, introductions,
navigation, page metadata, reference material, and API documentation.

When introducing a character:

- On first mention, name the role: “Sammy, a speaker, ...”.
- After that, use the name naturally.
- Use “they” for all characters unless quoting a real person.
- Keep names, roles, and circumstances stable across pages.
- Do not introduce a new named character without updating this guide first.

Keep examples real:

- A character makes a scenario readable; it does not make a command correct.
- Every command, configuration snippet, and output shown through a character
  must be executed or explicitly labelled unverified.
- Use the same sample event, room, talk, schedule, and recording across pages
  where possible.
- Do not invent a fictional outcome that differs from what the software
  actually does.
- Do not let the narrative override accuracy.

Avoid stereotyping and overfamiliarity:

- Do not assume technical skill from a role.
- Do not imply that speakers are non-technical or that administrators are the
  only technical readers.
- Do not use characters as a substitute for explicit prerequisites.

Example characters appear in these areas:

| Area | Characters | Notes |
|---|---|---|
| TL;DR | Otto, Anne, Sammy, Vera | Inside concrete setup and review scenarios. |
| Tutorial | Sammy, Otto, Vera, Anne | Follows one event from setup through review and administration. |
| How-to guides | Varies by example | A named character may appear inside an example scenario. |
| Developer manual | Dana | Technical examples and extension scenarios. |

### Changing the character set

Add a new character only when:

- an existing character cannot reasonably represent a required scenario role;
- the new role has distinct documentation needs;
- the set would still remain small, ideally no more than five or six.

When adding one:

1. Update this guide first.
2. Update the example-scenario mapping.
3. Check audience statements and manual indexes; they must use roles, not
   character names.
4. Check for inconsistent uses of the old characters.
5. Ask the user to approve the change.

## 6. Admonitions

Admonitions carry information the reader should not miss. Each one has a
title. Use them sparingly; ordinary emphasis belongs in prose.

!!! note "Background"
    Context that helps the reader understand the task but is not required to
    complete it.

!!! tip "Shortcut"
    An easier or safer route, or confirmation that a step is low-risk.

!!! warning "Likely mistake"
    Something that commonly goes wrong, or a default that is unsafe outside a
    test setup.

!!! danger "Destructive"
    An action that can delete data, break a working system, or publish
    something that cannot easily be undone.

!!! bug "Known defect"
    Current behaviour that differs from what the rest of the documentation
    leads the reader to expect.

??? example "Worked example"
    A longer example, complete file, or extended walkthrough. Expand it to read
    the details.

Additional rules:

- Place the admonition next to the statement it qualifies.
- Do not create a new section solely to host an admonition. Edit the existing
  section instead.
- Do not repeat the same statement in a paragraph and in the admonition
  immediately following it. Fold the duplicate into one place.
- Keep at most one bug admonition on a page. Separate affected pages may each
  carry a short admonition for the same defect.
- Do not use a bug admonition for a planned feature. Use an improvement note.

### Bug admonitions

Use a bug admonition for current behaviour that is incorrect or differs from
what the documentation otherwise leads the reader to expect.

- Use `!!! bug` with a short title that names the defect.
- Explain the current incorrect behaviour in one paragraph.
- End with the exact link text **“This bug is tracked here”**.
- Link to the specific issue. Put implementation details and reproduction
  steps in the issue, not in the admonition.

```markdown
!!! bug "Final review comments are not persisted"

    A submitted final-review comment is not saved to `commentlog` or shown to
    later reviewers.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/51)
```

If an existing section already asserts the intended behaviour, do not leave it
unqualified. Either rewrite it to describe current behaviour and add the bug
admonition, or keep the intended statement with the admonition as the explicit
reference to the outstanding bug.

A page may omit a known bug entirely. The issue is the record; not every known
bug needs an admonition.

### Improvement notes

Use an improvement note for a possible feature or change that is not current
behaviour. Do not describe it as a bug.

- Use `!!! note` with a short title that says the feature is planned.
- State the current limitation and the planned change.
- End with the exact link text **“Implementation is tracked here”**.
- Link to the specific issue and apply the `improvement` label.
- Repeat the note on each page the change affects. Do not replace it with a
  bare cross-link to another page.

```markdown
!!! note "Independent audio handling is planned"

    A planned setting would let extraction and normalization be enabled or
    disabled independently.

    [Implementation is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/55)
```

If another non-bug issue type is created, use a note with link text
**“This <type> is tracked here”** and apply a matching label.

## 7. Current, intended, and unavailable behaviour

The documentation describes what the current code can do. Planned or intended
behaviour belongs in an issue, and in an admonition only when the reader needs
the qualification.

- Document intended behaviour only when it is achievable with the current
  code.
- If a bug prevents the intended behaviour, document what is currently
  possible and use the admonition to explain the intended behaviour.
- If the intended behaviour is narrower than what the code currently allows,
  document the narrow intended rules and use the admonition to say that the
  checks are not as strict as they should be.
- If the intended behaviour includes options the code cannot currently
  provide, document only the options that work and use the admonition to name
  the intended but unavailable option.
- Do not add a new section solely to describe intended behaviour.
- If an existing section mentions related behaviour, adding the intended
  behaviour can be reasonable, but not when the section is only an example.

Distinguish the three cases:

| Case | Documentation |
|---|---|
| Current behaviour works and is intended | Describe it directly. |
| Current behaviour is incorrect | Describe current behaviour and add a bug admonition, or document the intended behaviour with a bug reference. |
| A change is possible but not implemented | Describe current behaviour and add an improvement note. |

## 8. Issue links and labels

- Link to a specific Salsa issue:
  `https://salsa.debian.org/debconf-video-team/sreview/-/issues/<IID>`.
- Do not leave the generic issue list in committed documentation.
- Bug issues use no tracking label by default.
- Improvement issues receive the `improvement` label. Create the label first
  if it does not exist.
- Keep the issue body detailed and the documentation link short. The issue is
  the record of reproduction, proposed fix, and tests.
- Annotate the matching `TODO.md` entry with `Tracked in: <issue URL>` when the
  entry is migrated, unless the user asks otherwise. `TODO.md` remains
  untracked unless requested.

## 9. POD and generated documentation

POD is the source for the command-line and internal API reference pages.
Generated pages carry a header such as “Generated by
`docs/tools/gen-cli-reference.pl`. Do not edit by hand.”

Rules for POD:

- Do not use `!!!` admonition syntax in POD.
- Use a `=head1 BUGS` section for a current defect, with prose and a Salsa
  issue link.
- Use a `=head1 KNOWN LIMITATIONS` section for a limitation that is not a
  tracked defect, with prose and a link when an issue exists.
- Link to the issue with `L<issue 51|https://.../issues/51>` or a similar
  descriptive label.
- Keep the POD and the rendered Markdown in sync. The generator may render
  `BUGS` and `KNOWN LIMITATIONS` as ordinary headings and paragraphs;
  converting them to admonitions is optional.
- The `x-sreview-docs` blocks in `lib/SReview/API.pm` are OpenAPI data, not
  POD, and may continue to render Markdown admonitions.

When a generated page changes:

1. Change the POD or OpenAPI source.
2. Regenerate the page with the appropriate tool, normally
   `make -C docs generate`.
3. Rebuild with `mkdocs build --strict`.
4. Run the POD syntax test, `prove -l docs/tests/140-pod-syntax.t`.

Do not edit a generated Markdown page directly.

## 10. Review checklist

- [ ] The page describes current, tested behaviour, or labels what is
      unverified.
- [ ] The example uses a character defined in this guide, and the first
      mention names the role.
- [ ] Role terms, not character names, are used in audience statements,
      reference material, and navigation.
- [ ] The page states prerequisites separately from the narrative.
- [ ] The example does not rely on unstated technical knowledge.
- [ ] The text does not use “simply”, “just”, or “obviously”, or unsupported
      “always” and “never”.
- [ ] Terminology and abbreviations are consistent with the glossary.
- [ ] Each admonition has a title and the right type.
- [ ] A bug admonition links with **“This bug is tracked here”** to a specific
      issue.
- [ ] An improvement note says the feature is planned, links with
      **“Implementation is tracked here”**, and the issue has the
      `improvement` label.
- [ ] The same statement does not appear in both a paragraph and the
      admonition that follows it.
- [ ] A generic overview page has no bug admonition or edge-case bug detail.
- [ ] No new documentation section was created solely for intended behaviour
      or an admonition.
- [ ] Generated pages were regenerated from their source, not edited by hand.
- [ ] `mkdocs build --strict` passes.
- [ ] `prove -l docs/tests/140-pod-syntax.t` passes after POD changes.
- [ ] Every changed page renders and every issue link resolves.

## 11. Changing this guide

Update this guide before changing a convention. Check the affected pages for
inconsistent usage, and ask the user to approve the change.
