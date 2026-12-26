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

## Narrow corrective source; pending actual native retest

Layout-only code checkpoint `e4bcecb9d257d2761e5d71affefe1df7a3409743`, test checkpoint `7e88763369838359e88016339900b6c5a7214fc2`.
The day heading now uses non-wrapping text with explicit horizontal minimum width. No scheduler, RSVP, calendar state or conflict rule changed. Added actual native regression checks at every physical size for a compact heading immediately under tabs, first agenda row immediately beneath header, all current-day fixture rows fully inside viewport and 30–160 logical pixels high, existing legal RSVP visible without forced scrolling, and actual physical PNG dimensions.
Corrected native images and functional test are pending the next approved renderer slot. No aesthetic acceptance until actual before/after inspection.
