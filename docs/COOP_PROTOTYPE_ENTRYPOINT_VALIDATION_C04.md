# Limited local-network prototype: actual entrypoint validation

Exact integrated QA source `54454efbb59c0f4abe415de28cea696880f43c6b`,
tree `9f1ed81399da29424f77ebf8ef32c6cb54d3b9af`, sole parent
`9033719284ff2d5c1366d84d7d41b5263d4cca93` (core development
candidate). Separate UI candidate `8cf9703c114298fa38749be9ba9e248b8c1d1c5b`.
This QA child adds only Main UI, its network menu and actual entrypoint
test. No main/release change.

After cloud scratch reset, exact cold import and all five check-only
scripts (Game, CoopSession, UI, UI helper, actual peer fixture) exited 0.
Actual Godot 4.8 headless process tests with real Main scene and actual
Control pointer input, not a native visual capture:

- Host: 92/92, eight real pointer dispatches, exit 0.
- Guest: 99/99, eight real pointer dispatches, exit 0.
- Both concurrent independent processes: 37 seconds elapsed,
  2026-12-26 22:37:02–22:37:39 UTC, min available 8,816,832 KiB,
  memory guard did not trigger. Loopback IPv4 only.
- Solo: 35/35, six real pointer dispatches, exit 0 in 13 seconds,
  2026-12-26 22:38:00–22:38:13 UTC, min available 9,086,164 KiB.
  **226/226 checks, 22 actual Control pointer dispatches** total.

The host and guest truly used separate processes and isolated synthetic
profiles. Host-only invitation code verified, incompatible real protocol
and incorrect invitation rejected before guest assignment. Assigned
separate existing eligible world hero had actual independent authoritative
dungeon reservation; host simultaneously held their own separate dungeon
job. Actual host UI x20 initiated shared clock progress; actual host
canonical receipt and durable saved data matched the guest projection.
Repeated exact RPC sequence did not reserve or reward again. Real
disconnect/reconnect preserved same assigned hero and last receipt.
Actual guest five-minute rest and next tower both reserved and settled;
guest observed advancing host clock, had no local world/save or speed
authority. Separate actual solo Main creation, original local save and
durable solo dungeon receipt passed. Host save isolated from ordinary solo.

Raw SHA256 host `cb41c4fc4149c64a1099b1f1d014262125b9e462c278943aa8a6f7918d53a184`,
guest `8b4a40df25f5b4336c91709cfbd180aeb40aed0b2536d3a1ba6a4929470451d6`,
solo `668dd138fa6acb1a3ec851a5fe94e9bba1318d9501cc8041101d6b229a55a343`.
Clean actual synthetic host save SHA256
`0ac394c82f59456ca226956d639c518f71642904f685aa32dcaae779632a8e77`,
solo `d65c29680bf4d16f0d05e8e5188bba10b7346a5cf0263312a5d834c93464652f`.
Actual raw and synthetic save artifacts retained separately; no invitation
codes or private Library references published.

**Scope limit:** this is a tested restricted LAN prototype, not complete
co-op, not custom new guest character, shared party combat, full guest
guild/inventory/market/arena/raid UI, public server, WAN or production
release. Guest controls one assigned existing real hero. Custom peer
actors, full per-player authority and durable fault testing are distinct
future gates; do not infer them from this test.
