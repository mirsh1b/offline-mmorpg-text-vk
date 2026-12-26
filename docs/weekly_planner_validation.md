# Weekly personal planner — actual validation

Future branch only, based on the individually tested Season/Tournament branch. No merge into release.

## Actual backend and Control test (before visual correction)

Exact tested code: `5e325791072998d0d5f9f0e4714c4c56ddcd5522`.

One bounded actual native X11 Godot 4.8 process, software GL llvmpipe, authenticated local Xvfb, one worker, isolated synthetic Game profile; same-base pre-imported asset cache copied without a fresh import. No user save. Memory guard did not trigger.

Actual final output:
```
WEEKLY PLANNER QA checks=244 failures=0 pointer_clicks=13
NATIVE_EXIT=0 MEMORY_GUARD=0
```

Actual physical windows in the log: 1280x720, 1920x1080, 2560x1440; PNG dimensions matched exactly. The intentionally invalid save directory generated the expected warning.

Coverage: actual independent full-team approval, recurring overnight spans and exact concrete RSVP keys (only next 24h); no future RSVP actions; stored work vs unknown/inferred work; no false season-boundary conflicts inside work or sleep; real game GUI pointer navigation and read-only state; failed durable reserve no optimistic booking; accepted and withdrawn RSVP only after actual canonical second; known conflicting other-team/Guild accept withheld with withdrawal preserved; actual roster departure invalidates stale press before reservation; real guild plan attendance, actual pending/compute/due for sleep, raid and party; actual bracket fixture and no fabricated winner; no planner-driven reward or mutation.

**Visual acceptance failed in independent inspection after the functional pass.** All three original captures contained an oversized vertical blank before agenda rows because a non-expanding wrapped label in the heading received essentially no horizontal width. They are original defect evidence, not acceptable premium screenshots.

## Narrow corrective source and honest partial retest

Layout-only code checkpoint `e4bcecb9d257d2761e5d71affefe1df7a3409743`, test checkpoint `7e88763369838359e88016339900b6c5a7214fc2`.
The day heading now uses non-wrapping text with explicit horizontal minimum width. No scheduler, RSVP, calendar state or conflict rule changed. Added actual native regression checks at every physical size for a compact heading immediately under tabs, first agenda row immediately beneath header, all current-day fixture rows fully inside viewport and 30–160 logical pixels high, existing legal RSVP visible without forced scrolling, and actual physical PNG dimensions.
Actual native `7e88763369838359e88016339900b6c5a7214fc2` reached all three requested window geometries and captured three original corrected PNGs. Visual inspection confirmed the header gap fixed and all three current-day fixture rows, legal RSVP, party and footer visible even at 720p. This run exited 1 after the intentional durability fault, because the GUI fixture retained a Control freed by the wall-clock refresh before pointer input. This is partial geometry evidence, not a full functional pass.

## Final actual native weekly pointer and compact-layout validation

Exact runtime+QA source: `fc7c0331a0e8c5e0227ae1c5d1e84f0b173aef88` (`54713cd557d3d92eea4a5e0cb2e49515a4ebee13` production pointer fix). Standalone test script check-only exited 0; one bounded native X11 Godot 4.8 software GL llvmpipe actual synthetic world, one worker, no asset import or user save. The corrected weekly mode uses actual state signature rather than paused wall-clock refresh. Its left pointer event/focus lifecycle defers changed-state periodic refresh until actual release dispatch; the fresh exact row/action/revision/tenure callback remains the authority. 6/24-hour refresh and gameplay state are unchanged.

Actual final output:
```
WEEKLY PLANNER QA checks=309 failures=0 pointer_clicks=13
NATIVE_EXIT=0 MEMORY_GUARD=0
```

All original backend assertions, compact native geometry at 1280×720, 1920×1080, 2560×1440, and new exact live Control assertions passed. Actual unchanged paused planner kept its Control and canonical digest stable across >5.3s elapsed wall time. During a real held player RSVP press, a separate NPC independently entered and settled its actual legal RSVP through the canonical Scheduler. This changed the factual signature; >5.3s later the original player Control remained alive, no premature press occurred, refresh was pending. On actual release one pressed signal dispatched, fresh current presentation resumed and the legal player RSVP remained pending until real canonical completion. This uses one input, not a repeated click or a direct signal emission. If a render had freed a Control before any pointer input, the fixture permits only one identical visible row/action/revision/tenure replacement before the first input, never a click retry. The intentional unwritable-save warning was expected, with no optimistic reservation. Unsupported software-renderer V-Sync warning only; no script errors or memory guard.

Three final actual pristine native captures are byte-identical to the inspected corrected partial PNGs, preserving the visual state on the exact final source. Physical dimensions and SHA-256:

| Physical window | SHA-256 |
| --- | --- |
| 1280×720 | `87e7840cf4111b247d17cec9df47ddedeefbfec24282451f4bd15658d4fcc207` |
| 1920×1080 | `2dcb5b04d26548f3343547485d07404d6102eb9a520fd4f3926f0b0b0d09f48e` |
| 2560×1440 | `0dd7c615cde3496ba8bade35ca24dec954c070f99e796ce795e601ccf2f3e23a` |

Raw final Godot log SHA-256: `65e50da0b354c6495e21eaf3d610996770dfb4ddee2560abbbf1696e7f7b5f9e`. Final aesthetic approval and integrated cross-feature QA remain separate decisions; this is a future branch, not published beta.2.
