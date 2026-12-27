# Beta.4 full co-op handoff — development draft, not released

## Published baseline
Public beta.3 is current `main` cf1993728f7f46f6a1b04d49d02973825aade6c5; gameplay source is 18963aa49cbd2c24f85f562d52fa5453ab0e2fbc. Official run 52030391657 succeeded; game 0.2.0-beta.3 SHA256 e4c093722d57ec0531fadc1fd400c9f0ff089c9c58bf585e5d6b3f8b5218e295, 177781880 bytes, unchanged Launcher 1.0.0-beta.1. Public release: https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/tag/beta-v0.2.0-beta.3-launcher-v1.0.0-beta.1. The actual beta.3 integrated guest shop and host restart smoke completed 285/285, fresh solo 38/38; exact old beta.1 equality gate failed in 52027537402 and was disclosed, not claimed compatible. Beta.3 currently only basic own guest actions, not full co-op.

## Work in progress
Active integration branch: `develop/rubezh-beta-4-integration-draft-cf199` (inspect actual branch HEAD before editing; no changes to `main` or public beta channel during this work).
- 3d8e45ad543086dae6841413ea956d61ade9edb2: exact StageC+Deputy 1cc8a05093923a41b7411223f2ecf69107adc7d2 fifteen production paths on cf199 baseline. Real actor-aware membership, rank/deputy, treasury/bank/policy authority; source only, NOT_RUN.
- 13aaf4cb2cac955d723858da3b826f7d38dfa7ff: Trade core a71fa13f07120e8f63bfb1b5af43c19cdeb27590 merged with StageC/deputy. One authenticated command channel, one v6 custody/ledger/generation proof, explicit two consents and retained pair receipt. Isolated older trade service 35dce650c41977c45da4336fa48427186abeb9ef passed 119 checks; integrated host trade not yet run.
- 2eb1250c9202b03f77e722e1595e80d21b40c792: unique raw pending social receipt accumulation (no overwrite, bounded fail-closed) and exact co-op-only clock stop between due events after a custody fault. Source only, NOT_RUN.
- 279ea3c686b425b17b638c0262466fc94561a356: guest social/deputy UI 2aeb5c9442677644b24be5cd41a4c6e061479e39 and direct Trade UI eb83b614568a9577ca5e781b27b4e9aa458f3d29, one dynamic menu, one section mount, actual role permissions/private revocation and trade revision. Source only, NOT_RUN. Full guest economy pure quote projection 782a00efba4cf3fc78f7907e9268c9101c67de0e separate; final helper/menu integration pending.
- ac99b65a1fbb211b52a95a79d39e27155b616c97: ordinary auto shared combat source 8fea90138fd9030b837b8b4293862550dffba28d + exact contract-only guildless sentinel/party tenure successor fb8279d6f63d9d750773d4f841b2499a214e8c98. One authenticated actual human offer/explicit assent/sealed real Scheduler reserve and guest account proof; actual shared receipt option6, host viewer projection and own guest reward, preserve Trade/role/social/pending and clock. Source only, NOT_RUN.
- Current checkpoint integrates v6 migration and actual human party_tenure source 2a16f78a2296355b5e59be30405f43734d8131cb. Existing v6 takes precedence; absent v6 validates actual v5 with source/destination leases and exact source hash, initializes only actual new authority/empty trade ledger, staged full loader and atomic new v6 write with original timestamp, checks source unchanged and same world/account/clock/RNG/active jobs, then offline catch-up. Original v5 preserved as backup; no fresh fallback, solo unchanged. Source only, NOT_RUN; expanded guest PvE, shared manual/Team/tactical/tournament, final v6 chat/render ledger fields and true UI remain mandatory.
- Future tactical/tournament actor contract a6e4b55516c23f2cd8020d9ba3e24790d5d8e9bf separate source from StageD service contract: actual real actor role/title/consent target and exact current epoch/tenure, shared tactical and tournament booking deliberately not exposed until coherent hybrid proof. NOT_RUN, not merged.
- Guest battle render source c8633bd51e3b750b6ed1dff5bc2005bfbc593105 separate, actual StageD authority/frozen receipt packet transport required. Future Team Archer final source+existing QA expectation 77107fd83d4cba6110c2690a90bea67e2be2eaf4 (production e5d3568b9b6e479008b70b035e4d53634ddb5c47) separate and NOT_RUN; do not activate unreviewed graphics.
- Real human chat standalone source 49b5a049d7e6badb67905d6682b02d5c0fee5a48 separate: immediate actual durable save at paused world time, separate monotonic chat sequence, no Scheduler receipt/reward/time advance; own authorized guild tenure or persistent party membership generation, private views and revocation. Integrate exact v6 fresh ledger/host frozen proof and actual UI only after coordinated schema. NPC timed quick replies remain separate.

## Full beta.4 blockers and ownership boundaries
1. Explicit v5→v6 safe validated-copy, separate leases/paths and backup; original v5 bytes never overwritten/deleted; source valid actor/ledger/jobs/custody and original saved_at preserved, new exact v6 ledger fields initialized only when absent by migration, no fresh fallback. Protocol3 rejects beta.3 peers. Solo v4 remains untouched.
2. StageD actual shared party/guild/raid/war/mass/arena and manual combat, two real human consents bound to exact current immutable job/roster, real guest own PvE/progression and lawful Team/tournament/tactics/attendance. Do not equate group membership with battle consent. Preserve StageC actor-aware role/treasury/bank/loot/policy and ordinary no-tactics tournament contract.
3. One exact Game/Session/Scheduler authority: no Game.player swap, no NPC impersonation, one actual canonical receipt and same immutable save generation. Frozen views merge economy+social+trade and future shared battle receipt projection, stale private scopes revoked before render. Real trade proof is independent ledger (never fake Scheduler job). Pending/indeterminate freeze, true save failure rollback only before verified rename; never expose staged private state.
4. Full guest UI with genuine actor-specific economy/auction/gear/shop, group/calendar/roster/role/deputy, trade terms/current consent/receipt, lawful battle controls and battle packet, actual private report/provenance/context/chat. Current StageC/Trade/render sources are not a full playable release.
5. Merge source contracts on the isolated branch, review exact direct blobs and shared Game/Session/UI hooks. Few essential fresh actual tests later (real host/guest actions and shared consent/durable restart; actual normal/fault/authority/upgrade flow; current solo). No old-save broad suite or repeated optional tests without explicit approval. Do not publish intermediate beta.4.

## Resume / build commands (only when separately authorized to run tests/build)
```sh
git clone --branch develop/rubezh-beta-4-integration-draft-cf199 https://github.com/mirsh1b/offline-mmorpg-text-vk.git rubezh-beta4
cd rubezh-beta4
git rev-parse HEAD && git status --short
# Pin official Godot 4.8 stable used by .github/workflows/windows-release.yml.
# Fresh isolated QA XDG_DATA_HOME / config/cache directories; never use live saves.
godot --headless --path . --editor --import --quit
godot --headless --path . --check-only --script res://scripts/game.gd
# After final exact reviewed source/version only, official release workflow handles
# pinned Windows export/PE + embedded PCK checks, immutable assets, public hashes,
# and beta pointer last via explicitly authorized release-request/beta-<exact-main-SHA>.
```
These commands are future instructions, not a claim that the current beta.4 draft parses or runs. Keep checkpoints on this branch with exact source state and actual test status.
