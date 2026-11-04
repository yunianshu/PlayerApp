# Post-run stretch: verified order, text-first guidance

The public course page https://show.gotokeep.com/course/573ad4af7dad26e77f070a7e was checked on 2026-11-04. Its ten displayed steps are used only to establish movement order and durations:

1. Left hamstring: 20 s.
2. Right hamstring: 20 s.
3. Left quadriceps: 30 s.
4. Right quadriceps: 30 s.
5. Wall-supported left glute: 20 s.
6. Wall-supported right glute: 20 s.
7. Upper back: 20 s.
8. Lower back: 20 s.
9. Wall-supported left calf: 30 s.
10. Wall-supported right calf: 30 s.

These add up to 240 seconds. The source page advertises five minutes, but does not establish the remaining transition timing. RunTrail therefore displays four minutes and adds no guessed rests or transitions. Each side is its own complete step; there is no halfway switch-side cue. Twenty-second steps still announce ten and five seconds remaining.

## Media and guidance boundaries

The desired male-instructor training videos have not been verified. The public page's male cover and female action thumbnails do not establish the phone's training-media variant. The existing bundled outdoor male clips are not verified Keep course media; the glute and calf clips also do not demonstrate the new wall-supported movements. They are not reused for this sequence, mirrored, relabeled, or deleted from the repository.

Every new post-run step intentionally has `anim: null`. The player immediately shows original muscle-reference artwork, explicit text that no matching demonstration is available, and original general written guidance. The muscle diagram is labeled as a reference, not an instruction pose. This is not presented as a complete reproduction of the Keep demonstration. Unfamiliar or painful movements should be paused rather than inferred from the diagram. No Keep videos, voice, thumbnails, or proprietary material were copied into the app. A future media replacement needs verified movement/side matching and permission to reuse the material, rather than assuming public visibility permits redistribution.

The six-step warmup and its media mappings are unchanged. The run summary, course card, player and completion screen derive their duration from the course data. No database schema, saved run, training plan, or completion-history migration is introduced; CoursePage only returns its completion/quit result to its caller.

## Playback and acceptance

- Pause freezes the timer. Switching steps while paused preserves pause and resets the selected step's duration.
- Quit confirmation freezes the timer and queued speech; cancelling restores the previous running/paused state unless a lifecycle interruption occurred.
- Leaving the foreground pauses the timer and speech and requires an explicit resume. Existing warmup video loops are not stopped by these controls. Platform Back uses the same confirmation.
- Pausing, changing steps and disposing stop obsolete queued speech. Resuming repeats interrupted guidance.
- Media probes use a generation check so a late load cannot replace a newer step's fallback.
- Narrow screens and enlarged text use a scrollable layout; Chinese and English labels remain usable across all three themes.

Automated coverage is in `course_test.dart`, `stretch_course_flow_test.dart`, and `end_run_flow_test.dart`. Tests cover all ten real timer boundaries through 240 seconds, missing media, side labels, announcements, pause/skip/back/quit/lifecycle, completion return, unchanged saved-run data, and 320-pixel layouts at 1.8x text. Optional `STRETCH_PREVIEW_DIR` captures the actual Flutter fallback screen. Passing host Flutter tests does not establish HarmonyOS/Android hardware playback, speech, or device lifecycle behavior.
