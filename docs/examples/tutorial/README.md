# Tutorial example files

| File | Purpose |
|---|---|
| `schedule.yaml` | The chapter 4 tutorial schedule: two rooms, three talks, tracks, speakers, and a `can_inject` flag. |
| `seed-recordings.sh` | Adds the chapter 5 recordings to the quickstart lab. It ensures the 13:00 recording and adds a deliberately late 13:15:10 main-room recording and a 14:00 workshop recording. |

Run `seed-recordings.sh` after the quickstart lab exists and the tutorial
schedule has been imported. It needs `ffmpeg` on the host.

The recordings are synthetic `testsrc2` and `sine` output. They contain no
third-party media.
