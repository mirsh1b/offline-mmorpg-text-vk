# Stage2 corrected cross-domain independent QA: actual season proof

Tested exact QA child `4abd48adaff50fa8faf18596fe89b1d49247d362` tree `0ea3975c1bd4ffa8ac4e8a9ed25fc5c841e336b3`, direct parent corrected production `8bb12851a476c58001dc1af6b38b28791d55048d`. This is a QA-only branch, not a production merge or release.

## Actual bounded run

- Explicit independent guarded `season` case, one Godot 4.8 headless process, clean exact checkout before and after. Synthetic 1000-NPC world, one worker, fixed approved wall limit 300 s, startup floor 5 GiB, live memory guard 3 GiB; no user/live save or additional process.
- Terminal raw console: `A5 STAGE2 CROSS-DOMAIN QA checks=166 failures=0 direct_noncombat=true retained_compact_custody=true complete=true`.
- Engine and wrapper exit 0; actual wall 110.115 s, peak child RSS 985064 KiB, minimum available memory 8446296 KiB, one launch, no resource stop. Four expected negative-test warnings (deliberate missing-directory write, invalid forged bracket, rejected sync/async writes), no failures or script errors.
- Raw console SHA-256 `b0b03091db0cbb01e21dfceb310d0e282c99dd97fb180e83cbdb40e7bc3acf65`. Original raw run evidence retained privately, transferred independently and all archive members re-hashed; no private fixture bytes or source IDs in this repository.

## What passed

1. Presence-based malformed cross-domain noncombat contexts rejected before initialized/empty scheduler mutation; exact state/RNG/energy/caller preservation. Staged context and result/options residual tags rejected even with recomputed result digest. Real ordinary rest positive reservation/rollback validates and restores state.
2. Actual ordinary-only NPC 5v5 tournament reservation/rollback, current per-actor consent including true leave/rejoin, engine result and receipt, save/reload and no replay at same boundary. Deliberate failed durable start restores all state.
3. Actual retained compact tournament proof after separate synthetic full-ring retention shape. Untampered staged positive copy loads complete Game, while shape-valid malicious historical actor XP receipt reusing actual tournament ID/digest/time is rejected across the staged actor/bracket custody map before live replacement. Failed clone cannot sync/async overwrite, original fixture/control hash and canonical state unchanged. Synthetic retention ring and forged award are negative/validator inputs only, not claims of played actions or rewards.

## Not run

Separate `pending-pair` workload is **NOT_RUN**. A previously verified genuine NPC-only positive does not prove a second distinct NPC-only positive. No pending two-positive or extra runtime performance claim. The combined future Stage3 and visual/other owner gates remain separate.
