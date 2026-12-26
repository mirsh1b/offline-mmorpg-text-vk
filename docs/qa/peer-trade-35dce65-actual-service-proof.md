# Independent actual direct trade service QA (exact 35dce65)

Tested production+QA source exactly `35dce650c41977c45da4336fa48427186abeb9ef` on develop/rubezh-stage3-peer-trade-a5, parent Stage3 41161. Source files before import clean. Service Git blob eb06920b5dac76a2db25bba5909fa9928d02fc98, test 76153051ae9d1cf820bbef01fe99b06d0eb3d366, contract doc cf35abb0fc3622fb675360141a6d27cfd52147b3. Godot 4.8.stable.official.6b1d9928d, binary SHA256 282e94c68452b889e85f8ce42bc08ddc3bab8fce0633c567ddd4856c02e1942a. Raw logs and generated UID metadata privately preserved (no private save or evidence links in repository).

Actual single-process sequence under resource guard, fresh isolated XDG/user path:
- Native project import: exit0, 20.106s, minimum available8197572KiB, peak RSS1181768KiB.
- Parser check-only exact focused test and imported service: exit0, .777s, minimum available9195292KiB, peak RSS122624KiB.
- Actual focused trade service QA: exit0, 2.354s, minimum available9065884KiB, peak RSS197836KiB, **119 checks / 0 failures**. Four real attempts at isolated atomic-file writer, **3 actual successful commits / 3 retained trade receipts**, including one real failed temp-path write before rename. No resource/wall guard stop; all engine processes exited.

The actual test used detached synthetic actors produced and rewarded/acquired through real Economy APIs. Real zero-gold item gift, paid bilateral physical exchange and exact gold conservation, legitimate two paid shop items with identical raw RNG origin but distinct persisted serial identities. Actual physical item transfer, immutable origin/stats and current ownership, no new mint or actor bag replacement. Spoof/nonhuman/ownership/equipped/escrow/active+blocked/guild/NPC duplicate/cap/hold/busy/stale/reconnect-expiry/cancel and typed ledger negative checks. Actual isolated writer fault preserved exact existing disk, actor/bag/item refs and ledger, both consents reset; exact current retry wrote once, reload of synthetic file and old offer replay returned same receipt without a repeated write. Public pair projection did not disclose counterpart's entire wallet.

Raw focused log reports:
```
PEER_TRADE_QA PASS checks=119 failures=0 actual_write_attempts=4 actual_commits=3 receipts=3 full_host_adapter=false
```
Actual immutable synthetic proof and raw logs retained in private evidence, archive independently rematerialized and all members checked. The source branch remains exact35d; this note is docs-only.

**Scope:** verified isolated trade service and real isolated atomic callback, not Game v5 host writer/lease/network/UI, no actual multiplayer trade or full co-op claim. No user save; synthetic files only. No fake Scheduler receipt, no actual StageB wiring. Future approved integration must prove real host+guest actual actors, both explicit current consent, exact frozen verified v5 generation/receipt, actual fault/reconnect/older autosave custody and authorized own UI views, while unaffected solo and early playable beta remain separate. Do not delay early beta with this unintegrated feature or claim trade available based on this pass alone.
