# Standalone battle report browser and live canonical DPS overlay

**Future additive UI only.** Exact reference `cda9f754c4dfa1b4e1d4cd1b7562dd5800528603` (7d18482 production timing reference + pure canonical report prototype). No legacy or production Game/UI/Combat/renderer/scheduler changes, no reward, no beta dependency. UI uses midnight steel, muted parchment, antique gold and actual side accent, with ordinary Godot containers and keyboard/mouse focus.

## Battle report browser

`scripts/ui_battle_report.gd` extends PanelContainer, independent of Game, UI owner or desktop session. Future Game/03 adapter attaches it as full content/overlay (recommended min 890×510), passes an already authorized archive and actor. Never pass reports from another world or disclose unrelated private histories. The browser does not fetch another actor's history, read NPC wallets, write game/save state, or generate/award anything.

- `configure(archive, actor_id, preferred_receipt="") -> bool`: validates actual archive through BattleReport.history, selects actual existing authorized actor participation only. Can be called before or after add_child. Empty archive/invalid receipt displays honest absence; no example fights.
- `close_requested` signal: owning view controls navigation/closure; no implicit Game changes.
- History filters `set_role_filter("all"|"active"|"passive")`, `set_mode_filter(kind or "all")`; `select_receipt(id)` requires visible actual actor history. Passive defense distinct from active play, no inferred career rewards or eligibility. Mode choices from actual archives only.
- Responsive left history, right team/result header with actual result, relative world clock, real rounds/initiative duration and separate manual waiting. Tabs are *Сводка и состав*, *Показатели бойца*, *Повтор боя*. Two team totals use exact available fields. Full 60-row Tree table scrolls vertically (no pagination or hidden row cap), filters sides and actual names/classes, sorts available metric descending with stable index and absent values last. Selected row details list only actual present counters; main row absent field shows “—”, not fake zero. No interpretation as dedicated healing ability.
- `seek_event(index)`: actual report timeline via Report.replay_frame. Initial -1, real recorded event 0..n-1, authoritative result n. Slider/deferred seek coalesces changes and commits drag at release; buttons previous/next/first/final reflect bounds. Display source/target and exact event text, round/time/HP/shield, not hidden future turn owner or missing effects. Mass snapshots explicitly label current versus last-known (stale) fighter rows. Silent/unretained/over-limit/no replay disables seeking with exact honest reason; aggregate remains available.

## Live auto/manual battle meter

`scripts/ui_battle_meter.gd` extends PanelContainer. Default compact HUD shows top three actual participants per team by selected available field and displays actual damage/DPS; player may expand full 60-row sortable table with separate damage received, shield absorbed, mitigation, real applied stun/control, actual control-turn count and vampirism. Default min width344, expanded min790 (user-opened overlay, not an automatic obstruction); `expanded_changed(expanded)` can let future renderer adapt arena layout. No 04 nameplate/camera or 02 speed controls modified.

Future adapter:
1. `begin(initial_units, detailed)` once per actual battle, passing **actual Combat initial roster** only. Component remembers stable identity/index/side; no future result/gear/session loaded. Detailed prefix recorded counters start at observed zero; silent encounter has unavailable counters, NOT zeros.
2. `set_prefix(events, visible_count, reset_boundary=false)` after renderer has actually displayed this many events. It reads only [0,visible_count), incrementally aggregates exact HP damage/received, shield damage/absorption, real vampirism/healing, hit/miss/dodge/crit and explicit recorded stun application/skips. It never consults later array elements or uses wall clock/animation frame speed to derive stats. Rewind to an earlier prefix resets observed counters; pass reset_boundary=true on explicit seek/restart (including seeking to the same event count but earlier canonical boundary). Rebegin if battle/immutable stream changes. Actual source event index is different from animation-frame count.
3. `apply_authoritative_snapshot(snapshot, visible_ms)` only when an actual `Combat.battle_snapshot(session)` or completed raw result reaches the **currently displayed canonical boundary**. Requires equal visible event count, canonical elapsed exactly matching supplied visible ms, same real roster/indices, matching actual event-derived counters. It supplements only available authoritative aggregate values (armor prevention, shield granted, CC turns etc). Reject a complete precomputed result before its full displayed event prefix. For silent combat the Game/renderer must supply actual final snapshot only at real final visible boundary; no hidden final stats leaked earlier. On later newly displayed events, old authoritative-only fields are omitted until the next exact snapshot; no stale number masquerading as current. This is presentation over trusted in-process Combat output, not proof of externally imported logs.
4. `meter_snapshot()`: detached visible prefix counters, actual canonical elapsed ms, present-authoritative flag/rows; DPS exists only when actual observed or authoritative damage and elapsed>0 are available. Formula:
   `damage HP * 1000 / elapsed canonical combat ms`.
   Event initiative time is converted via Scheduler's 1000ms/unit and cumulative ceiling; actual authoritative final duration agrees with canonical engine. Manual wait and playback x1/x8/x16 animation delays are excluded. At elapsed0 or missing counters UI shows “—”. The CC-turn counter is not reconstructed by guessing the origin of a stun skip. Explicit genuine applied-stun events are separate from actual credited CC turns. Mitigation and other unlogged per-event numbers are unavailable until actual same-boundary aggregate.
5. Rendering redraw is coalesced at <=10 per second using presentation timer only; counter ingestion is independent of redraw, no per-frame Game polling, no repeat aggregate of future event stream, <=60 rows and no copied giant log. Sorting is stable for missing fields, selected metric visible. Expand is explicitly user-controlled; renderer stays nonblocking and owns actual canonical battle/settlement. No action, clock or RNG changes.

## Actual focused QA

```sh
XDG_DATA_HOME=/tmp/rubezh-battle-report-ui-qa godot --headless --path . --script res://tests/ui_battle_report_qa.gd
XDG_DATA_HOME=/tmp/rubezh-battle-meter-ui-qa godot --headless --path . --script res://tests/ui_battle_meter_qa.gd
```

Godot 4.8 official Linux. Report UI **498/498 PASS**, four genuine controlled Scheduler completed receipts (active and passive 1×1, silent 5×5, actual detailed 30×30), no World-day or user save. Real independent SubViewport dimensions 1280×720, 1920×1080, 2560×1440, rather than a fixed 1920 stretch. Actual interactive filters/mass rows/sorting/missing class metrics/replay observed+stale labels/source event/initial-final controls/silent seek disabled. Actual header/history/main/CTA/table/detail scroll layout sizes all within viewport, vertical scroll present and no horizontal report roster/replay scrollbar:

| Viewport | history panel width | main roster width | main roster height | replay roster width | replay roster height |
|---|---:|---:|---:|---:|---:|
| 1280×720 | 238 | 968 | 332 | 968 | 285 |
| 1920×1080 | 308 | 1538 | 692 | 1538 | 645 |
| 2560×1440 | 320 | 2166 | 1052 | 2166 | 1005 |

Headless actual Godot control geometry/interaction assertions: no physical-display screenshot or pixel-art review claimed (cloud no display/Xvfb). Future integrated visual mouse/keyboard QA in actual Windows renderer remains required.

Live meter **2118/2118 PASS**. One actual 60-actor mass combat 541 events/4697 canonical ms; displayed-prefix x1 one-event and x16 batched approaches identical exact rows and DPS, zero elapsed unavailable, corrupted *unshown* future array ignored, early precomputed complete result refused, actual terminal data and silent terminal data only at visible completion, same-count rewind removes exact final stats. Actual unfinished manual snapshot and identical recommended legal choices vs actual auto raw result, exact same canonical DPS; actual compact top3 each side/expanded 60 rows tested. No source actors/RNG/report archive mutated. No new gameplay or rewards, no production renderer attachment yet. Total **2616/2616 checks**, only bounded real fixtures.

Actual local QA transcript SHA256:
- rubezh-battle-report-ui-qa06-final.log: `078057780273d714a5131852f16edfa8d98ee4caa585d8ff7e10695baa22c1c4`
- rubezh-battle-meter-qa06-final.log: `02ac6101b255c4546fef53b05a9d5538ca630c6b4ae7f543d3ff46b6c6c72a93`
