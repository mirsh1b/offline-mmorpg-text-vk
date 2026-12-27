# Early beta.3 release policy

This is a release-policy-only continuation of exact reviewed source
`18963aa49cbd2c24f85f562d52fa5453ab0e2fbc`, not a gameplay fix.

Official run **52027537402**, build job **160865923887**, completed all current
core, canonical, art, lease, world parity and 1440-minute soak gates and the
genuine three-/four-class legacy fixtures. The final historical beta.1 manual
report migration reader failed 2 of 30 checks: the exact post-completion
gameplay/asset/receipt/RNG aggregate differed in the compressed and raw old
fixtures. The old writer completed 18 checks without failure. The difference
was not diagnosed; this is not a compatibility pass. Publication was skipped,
and the existing beta.2 pointer remained unchanged. Raw official artifact
17943053499 (SHA-256
`efa353ce9aa4fd5b977e3e20b50099a38495efd2f8b80fc0a5dc6b872c765553`)
is retained with the failed run.

The owner requested an early playable beta with fewer repeated tests and no
historical-save compatibility requirement. For this one release, the retry may
reuse the already-completed **current-source** checks only if the exact reviewed
source is an ancestor, versions remain beta.3 game / beta.1 launcher, and the
only changed Git paths are this release policy and documentation. Actual fresh
solo startup, strict art, canonical production timing, release-tool tests, the
pinned Godot/Windows template, real export and PE/embedded-PCK/bundle verification
are still run. The existing immutable publication and public download/pointer
verification remain unchanged. The actual separately reviewed integrated
host/guest shop/reconnect scope was 285/285 and fresh solo 38/38; no new native
Windows runtime or historical compatibility claim is made.

For beta publication the historical beta.1 exact-domain compatibility check
is not required. This does not delete or overwrite old saves or alter gameplay.
Any other source change cannot inherit the shortened, pinned continuation lane.
The stable release path retains the original full current and legacy suite,
including the genuine beta.1 writer/reader equality gate.
