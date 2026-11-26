# Post-run stretch: verified order, side-matched video, per-second rhythm

The course content follows the plan page
https://www.calorietech.com/plans/573ad4af7dad26e77f070a7e (a public mirror of Keep
plan 573ad4af7dad26e77f070a7e), re-checked on 2026-11-07. Its ten displayed steps
establish movement order and durations:

1. Left hamstring (bend-over): 20 s.
2. Right hamstring (bend-over): 20 s.
3. Left quadriceps: 30 s.
4. Right quadriceps: 30 s.
5. Wall-supported left glute: 20 s.
6. Wall-supported right glute: 20 s.
7. Upper back: 20 s.
8. Lower back: 20 s.
9. Wall-supported left calf: 30 s.
10. Wall-supported right calf: 30 s.

These add up to 240 seconds. The source page advertises five minutes, but does not
establish the remaining transition timing. RunTrail therefore displays four minutes
and adds no guessed rests or transitions. Each side is its own complete step; there
is no halfway switch-side cue. Twenty-second steps still announce ten and five
seconds remaining.

## Demonstration media

Each step bundles a live-action excerpt from the corresponding exercise-library
source already supplied for the course. The 640×640, 25 fps H.264 files are
framed for a phone screen. Each excerpt keeps a single view of the full pose.
The calf clips use the side view to show toe placement against the wall, and
the calf cues describe the foot shown in that view.
`assets/videos/{anim}.mp4` contains the loop and `assets/exercises/{anim}.png`
contains a matching still from that clip:

| Step | Asset |
| --- | --- |
| 俯身左/右腿后侧拉伸 | bend_left/right_hamstring_stretch.mp4 |
| 左/右侧大腿前侧拉伸 | left/right_quad_stretch.mp4 |
| 扶墙左/右侧臀部拉伸 | wall_left/right_glute_stretch.mp4 |
| 上背部拉伸 | upper_back_stretch.mp4 |
| 腰部拉伸 | lower_back_stretch.mp4 |
| 靠墙左/右小腿后侧拉伸 | wall_left/right_calf_stretch.mp4 |

While the decoder prepares the video, the matching still shows the pose with
a small loading indicator. If playback fails, the still and written cues remain
available. When the still is unavailable too, the player shows text guidance.
Demonstration videos are muted and use `mixWithOthers` to coexist with music
and speech.
Side handling no longer relies on placeholder text: unilateral steps show a
persistent 左侧动作/右侧动作 badge over the media stage in every state.

## Per-second rhythm

Keep-style pacing runs through every second of every step, independent of the
voice switch:

- A countdown ring around the remaining seconds depletes smoothly each second
  (`TweenAnimationBuilder`, resets per step).
- A soft metronome tick (`assets/audio/rhythm_tick.wav`, generated click) plays
  every running second via `RhythmTick`; it reuses one controller with
  `mixWithOthers`, skips a beat if the previous one is still in flight, and
  silently disables itself when audio playback is unavailable. It never blocks
  the course.
- A light `HapticFeedback.selectionClick` fires every running second. The tick
  haptic deliberately bypasses `RunFeedbackDiagnostics` so the diagnostics log
  does not fill with one line per second.
- Voice guidance still announces half-time, side switches (warmup) and the 10/5
  second countdowns; the boundary second beats exactly once like every other.

## Playback and acceptance

- Pause freezes the timer, the rhythm (tick, haptic, ring) and queued speech.
  Switching steps while paused preserves pause and resets the selected step's
  duration.
- Quit confirmation freezes the timer and queued speech; cancelling restores the
  previous running/paused state unless a lifecycle interruption occurred.
- Leaving the foreground pauses the timer and speech and requires an explicit
  resume. Existing warmup video loops are not stopped by these controls.
  Platform Back uses the same confirmation.
- Pausing, changing steps and disposing stop obsolete queued speech. Resuming
  repeats interrupted guidance.
- Media probes use a generation check so a late load cannot replace a newer
  step's fallback. A controller whose creation failed is released in the
  background without blocking the fallback (video_player's `dispose` waits on a
  creation completer that never completes when creation failed).
- Narrow screens and enlarged text use a scrollable layout; Chinese and English
  labels remain usable across all three themes.

Automated coverage is in `course_test.dart`, `stretch_course_flow_test.dart`, and
`end_run_flow_test.dart`. Tests cover all ten real timer boundaries through 240
seconds, side-matched video assets bundled for every step, the per-second beat
(exactly one per second across a step boundary, stopped while paused), the ring
progress per second and its per-step reset, the loading/fallback layer after
media failure, side labels, announcements, pause/skip/back/quit/lifecycle,
completion return, unchanged saved-run data, and 320-pixel layouts at 1.8x text.
Optional `STRETCH_PREVIEW_DIR` captures the actual Flutter fallback screen.
Passing host Flutter tests does not establish HarmonyOS/Android hardware
playback, speech, or device lifecycle behavior.

## Media provenance note

The staged excerpts and stills come from the ten exercise clips already
provided with this project. Their source is the exercise library linked by the
plan page above.
