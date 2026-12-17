# 6. Cutting and previews

**Goal:** run the dispatcher, cut the two ready talks, generate their
previews, and open the review pages. Leave the incomplete second talk
waiting.

Chapter 5 left the quickstart and workshop talks with progress `done` and
the second talk with progress `running`. Detection only records raw files
and progress; it does not move a talk's state. The dispatcher advances a
talk when its progress is `done` and a matching action exists in
`state_actions`.

## 1. Run the dispatcher

```bash
docker compose exec worker timeout 120 sreview-dispatch
```

The dispatcher polls every ten seconds. It processes the quickstart and
workshop talks through:

```text
cutting -> generating_previews -> notification -> preview
```

`notification` is configured to `sreview-skip` in the lab, so it does not
send anything. `preview` has no dispatcher action; it waits for a human.

The dispatcher runs until the timeout stops it. Exit status `124` from
`timeout` is expected when the time limit is reached. You can also run it in
a separate terminal and stop it with Ctrl-C.

The second talk is not processed: its progress is `running`, and the
dispatcher only picks up talks whose progress is `waiting`.

## 2. Check the states

```bash
docker compose exec db psql -U sreviewuser -d sreviewdb \
  -c "select id, title, state, progress from talks order by starttime;"
```

Expected:

```text
 id |       title       |       state       | progress
----+-------------------+-------------------+----------
  1 | A quickstart talk | preview           | waiting
  2 | A second talk     | waiting_for_files | running
  3 | A workshop talk   | preview           | waiting
(3 rows)
```

The quickstart and workshop talks are ready for review. The second talk
remains unchanged from chapter 5.

## 3. What cutting produced

`sreview-cut` extracts:

- **main**: the talk itself;
- **pre**: up to twenty minutes of context before the talk;
- **post**: up to twenty minutes of context after the talk.

It uses stream copy for the video where possible, so most of the cut is not
re-encoded.[^keyframe] Audio is normalized (the lab uses the `ffmpeg`
normalizer), and the audio channels are handled according to
`audio_multiplex_mode` and any audio-channel correction. See
[Change audio normalization](../how-to/audio-normalization.md) to switch
normalizers or disable normalization, and
[Handle stereo versus separate audio streams](../how-to/audio-streams.md) to
match the recording system's channel layout.

The lab recordings start at the talk start, so there is no pre-context
video. The post-context is five seconds for the workshop talk. The
quickstart talk's post-context includes the next main-room recording (the
late second talk) because it falls within the twenty-minute post window, so
that post fragment is longer.

The intermediate collection is the lab's `public` directory. Find the files:

```bash
find docs/examples/quickstart/quickstart-lab/public -type f | sort
```

Each talk gets a path derived from its nonce and the review serial. The
files include:

```text
<relative>/main.mkv
<relative>/main.mp4
<relative>/post.mkv
<relative>/post.mp4
<relative>/audio0.{wav,ogg,mp3}
<relative>/audio1.{wav,ogg,mp3}
<relative>/audio2.{wav,ogg,mp3}
<relative>/pre.png
<relative>/post.png
```

The workshop path has a short post fragment; the quickstart path has a
longer one. There is no `pre.mkv` or `pre.mp4` in the lab, because the
recordings have no time before the talks.

`pre.png` and `post.png` are the credit images used on the review page. The
credit template is `docs/examples/quickstart/title.svg`.

The browser cannot read these files from the lab directory. The web container
serves the intermediate collection at its root, and the lab sets `vid_prefix`
to an empty string so the review page uses URLs without a prefix. On a
deployment where another host serves the intermediate files, set
`vid_prefix` to that HTTP(S) base URL. It is only the URL prefix used in the
page; it does not proxy the files. See
[serving the intermediate collection](../reference/concepts/architecture.md#serving-the-intermediate-collection).

### Why stream copy where possible

Stream copy avoids a quality loss and is much faster than re-encoding.
Cutting still re-encodes audio because it normalizes loudness. If the video
needs a fixup, the `cut_fixups` configuration can run a command on the main
file. The lab does not configure fixups; its `fixuping` state is skipped.

## 4. What previews produced

`sreview-previews` makes the cut playable in a browser. It checks the video
and audio codecs. If they are already HTML5-compatible, it copies them into
an MP4 or WebM container; otherwise it transcodes to the preview profile.

The lab's inputs are H.264/AAC and the lab sets the preview extension to
`mp4`, so the previews are `main.mp4` and `post.mp4`. `force_preview_transcode`
can force a transcode when the input bitrate is too high; the lab leaves it
off.

`sreview-cut` creates the `audio0`, `audio1`, and `audio2` files. The review
page uses those to let a reviewer listen to the available channels. The
final choice is applied as a correction and affects a re-cut.

## 5. Open the review pages

The overview lists the two ready talks. Open each review page from the
overview, or use the talk's nonce:

```text
http://127.0.0.1:3000/r/<nonce>
```

The review page should play the main and post previews. The pre video is
absent in this lab because the recording starts at the talk. The page also
shows the audio-channel players and the credit previews.

The review page is where chapter 7 starts. Do not approve or submit
corrections yet.

## Exercise

1. Run the dispatcher with a timeout and stop it when both ready talks are
   in `preview`.
2. Check the talk states and progress.
3. Inspect the intermediate files under the lab's `public` directory.
4. Confirm that the workshop post fragment is short and the quickstart post
   fragment is longer.
5. Open the review pages for the quickstart and workshop talks.
6. Confirm that the second talk still has progress `running` and no preview.

## Checkpoint

You should be able to show:

- quickstart and workshop talks in state `preview`, progress `waiting`;
- the second talk still in `waiting_for_files`, progress `running`;
- `main.mkv`, `main.mp4`, and `post` files for the two ready talks;
- `audio0`, `audio1`, and `audio2` files for the two ready talks;
- no `pre.mkv`/`pre.mp4` in the lab;
- review pages that play the main and post previews;
- no preview for the second talk.

## If it went wrong

### The dispatcher does nothing

Check that the ready talks have progress `done`. The dispatcher only picks up
`waiting` progress. If they are still `waiting` or `running`, rerun
`docker compose exec worker sreview-detect --verbose` and inspect
`raw_talks`.

### The dispatcher reports an error

The per-state script output is in
`docs/examples/quickstart/quickstart-lab/script-output/`. Look at
`cut.<id>.err`, `preview.<id>.err`, and the matching `.out` files.

### No preview files exist

Check that the cut produced `main.mkv` first. The preview step needs it. If
the cut failed, inspect the cut error log before rerunning the dispatcher.

### The pre video is missing

The lab recordings start at the talk start, so the pre fragment is empty.
This is expected for these talks. A recording that starts before the talk
would produce a pre fragment.

### The review page cannot play a video

Confirm that the preview extension matches the file that exists. The lab
uses MP4 previews. If you changed `SREVIEW_PREVIEW_EXTEN`, regenerate the
previews through the dispatcher.

### The second talk has no preview

Its recording starts ten seconds late and overlaps only 50 seconds of a
one-minute talk. Detection leaves it at progress `running`, and the
dispatcher ignores it. Chapter 5 describes the manual move to `cutting` if
the available material should be processed.

## What you learned

- Detection sets progress; the dispatcher advances state.
- `sreview-cut` produces main, pre, and post fragments in the intermediate
  collection, using stream copy for video where possible and normalized
  audio.
- `sreview-previews` makes the cut browser-playable. The audio-channel files
  were created by `sreview-cut`.
- The post-context window can include later recordings in the same room.
- The dispatcher stops at `preview`; human review is the next step.
- An incomplete talk stays waiting even though other talks progress.

[^keyframe]: If a cut starts inside a raw file at a point that is not an
    exact key frame, a small amount of video may be re-encoded so the cut can
    start at a key frame. See the
    [cutting reference](../reference/media-processing/cutting.md) for details.

## Next

[Chapter 7: Reviewing a talk in the web interface](07-review-web-ui.md)
reviews the quickstart preview, applies the required correction round, and
approves it for transcoding. The workshop can be reviewed the same way. The
[quickstart](../quickstart/docker.md) shows the dispatcher and review
commands if you want to run them outside the tutorial.

Keep the lab, the intermediate files, and the review pages for the next
chapter.
