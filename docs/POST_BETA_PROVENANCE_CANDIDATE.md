# Post-beta provenance/dialogue candidate (not beta.2 release)

Isolated branch based on recovered beta.2 2818d86. Do not release or merge into the published beta.2 source. The controller adds only receipt-backed observations of existing player item acquisition, a conservative detailed market view, and explicit typed local replies. No material catalog, drop odds, reward quantity, enchant cost/chance, pack, market quote, NPC pricing, currency, real payment or PvP reward changed.

## Boundaries

* `ReceiptProvenance.capture` accepts the exact transient Scheduler settlement packet, raw result digest and participant/time fields; `latest_committed` requires the actual corresponding committed receipt at the same clock boundary. The saved proofs preserve actual receipt ID/digest/context projection. They are checksums in a trusted local transaction, not cryptographic signatures against hostile code that can rewrite the whole save. The existing Scheduler receipt ring carries the raw result digest, not a separately authenticated context/outcome digest; retained historical receipts are cross-checked, older evicted ones retain the domain checksum.
* `GameProvenance.capture_reward` observes the actual item result only after the existing player reward/shop/pack settlement, and verifies the selected physical items currently exist in the actual player inventory/equipment with matching registered origin. It excludes passive defense, legacy and forfeits. For team/party results use actual individual player reward; for adapters that expose only initiator reward, no other player's reward is invented. Large bulk results record actual total and retained last 32 items; at most 96 acquisition rows, with explicit omitted and evicted counts. Existing actor item ownership remains authoritative; old items with no captured receipt remain explicitly without one, not backfilled. No origin is a new resource.
* `MarketProvenance` audits the actual actor/guild bank/active or blocked auction escrow custody and retained terminal sale history without mutating state. Completed sale raw volume and conservative comparable-price sample are separate from active opening/actual bid/buy-now asks; rapid resales and repeated pair samples don't masquerade as independent observed prices. No fabricated estimate when sales are absent, no inference that currently unobserved stock is globally scarce. Existing Auction estimated prices, listing fees and actual bid/settlement are unchanged. The new detailed view inspects only own item or current public auction escrow, and does not expose another actor's private inventory.
* `WorldDialogue` binds a fixed intent (specific current lot, recorded rare acquisition, own actual confirmed battle report with both active participants, or real guild plan) to the current source revision and typed audience. No free text, external server, automatic assent, invented acceptance, relation gain, reward, RSVP or purchase. The Game route is the ordinary existing one-second `chat_reply` scheduler job, with exact pending-context validation. A valid reserved intent whose source/recipient/scope goes stale settles once with action failure; there is no fabricated reply and no blocked scheduler. Private view requires recorded audience and current guild membership. UI shows confirmed dialogue in existing channel history, not copied into global automatically emitted chat; direct messages use «Личное». Existing legal group/application actions keep their canonical adapters. Legacy NPC autonomous chatter remains unchanged for a later explicit whole-stream replacement, not an additional automatic generator here.
* `MaterialLedger` is a versioned empty additive save ledger with independent custody conservation and receipt guards. There are **no approved material policies**. QA-only deterministic counter uses a controlled actual Combat receipt in a detached test, not production loot. Future material-specific Scheduler action kinds remain intentionally unsupported; the pure escrow/consume fold is structural QA only and must be wired with real reservation/authority/rollback/expiration before anybody receives or moves materials. No old saves receive retroactive grants.

## Atomic save/runtime

`Game.gd` only owns capture/attach and save integration (separate domain controller, no new combat worker path). A receipt observer attaches after Scheduler completion and before the existing atomic save. On sync or async successful commit, the exact frozen provenance snapshot is confirmed BEFORE pending outcome publication. Failed save retains old durable reservation, suppresses new origin/market and typed-dialogue success, and allows exact retry. New state is replaced functionally. v4 loader defaults an absent field to empty same-world state, validates the staged actor/receipt/escrow and pending typed context before replacing live state, and never resets user assets or RNG. Guild/source access is checked again on every message read; current membership invalidates the derived view cache.

## QA commands and current status

Godot 4.8, dedicated isolated XDG profile, no normal game save. `--check-only` for all changed source modules, launcher harness and scripts completed. Detached actual Economy/Timing/Auction/Combat/Scheduler fixture PASS 65/65 before runtime wiring; structural material movement fixture cannot be claimed as integrated Scheduler feature. Actual 1000 NPC Game test `res://tests/post_beta_provenance_game_qa.gd` PASS 57/57, exit 0, 12.5s, source b08293b9e2760b2db3d36713e71e0ac93c10961a, minimum available memory 8669 MiB. Intentional unwritable-save and damaged-copy warnings only. Raw actual transcript SHA256 621bf57a1fc50c5b94660bbd9a2f8387e4b096b9ad8d932375bae698d3ef62c6. Exact actual paid item source receipt, failed-save suppression/retry, private source/outsider denial, actual direct reply pending load/replay, real auction price, one-second stale refusal once and actor unlock, staged no-field and corrupt-copy rejection. Genuine released beta.1 source migration/parity and production viewport pointer QA are prepared but still await bounded resource coordination.

```sh
godot --headless --path . --script res://tests/post_beta_economy_dialogue_qa.gd
godot --headless --path . --script res://tests/post_beta_provenance_game_qa.gd
godot --headless --path . --script res://tests/post_beta_provenance_pointer_qa.gd
# On genuine prior source, copy only the QA script, not new production code:
godot --headless --path OLD_SOURCE --script res://tests/post_beta_provenance_game_qa.gd -- --write-old=/isolated/old.save
godot --headless --path . --script res://tests/post_beta_provenance_game_qa.gd -- --verify-old=/isolated/old.save
```

## Actual independent source-launcher fixture

A real beta.1 public-pointer source install completed previously with official bytes: game 177410808 / SHA256 698cd50388bb0a5a6a98f30d27da0fe565027dd51341e65c74be2d78e9a63c84, launcher 106633424 / SHA256 9c14c017b47ba137fbe5d5ee3756db711f5292120fee263ab1dc9f330f0c1b82. Both PE64 + embedded GDPC, actual TLS/storage, clean journal/stage/backup/lock, source Linux process guard; not native Windows UI/Play/helper. The disposable fixture was lost by executor reset. Only after beta.2 is genuinely public, restore exact beta.1 assets via their already observed immutable official release URLs and pinned exact SHA/size, then run beta2 against the actual public fixed pointer and independently verified expected beta.2 hash. This is a restored genuine old byte fixture, never a fake older/current version or test-network override.

```sh
mkdir -p "$XDG_DATA_HOME"
touch "$XDG_DATA_HOME/RUBEZH_ISOLATED_LIVE_QA"
# fresh disposable marked profile; only after public beta.2 and approval:
godot --headless --path launcher --script res://tests/updater_live_install.gd -- seed-beta1
RUBEZH_QA_EXPECTED_BETA2_SHA=<actual-verified-published-sha256> godot --headless --path launcher --script res://tests/updater_live_install.gd -- beta2
```

No actual beta.2 upgrade is claimed until the live pointer and resulting game-only replacement are observed, including unchanged verified launcher bytes and clean transaction.
