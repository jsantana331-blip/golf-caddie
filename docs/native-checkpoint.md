# Native Caddie checkpoint

The work is on `codex/native-caddie-foundation` in draft PR #23. Remote main and the live GitHub Pages deployment were verified at `23d138652f168d5e5e6723d4b6a2a10a5e96de0a`.

The branch adds course and tee selection, offline score persistence and active-hole resume, partial history, a versioned PWA JSON transfer, deterministic advice, on-device speech input with a text alternative, and a paired Watch message/reply spike. It also adds a measured carry bag and local practice plans with recorded outcomes and next-round carry-forward. Native storage writes a candidate atomically before replacing the visible store. Imported rounds preserve the PWA scorecard fields and original backup data. Stock yardages are separate from measured carry. Advice uses confirmed carry, a supported lie and a player-confirmed target. Weather, miss history and photo metadata are modeled for later adapters. Restricted play is enforced by the phone and service boundary.

See the [native setup and migration](../native/README.md), [product scope and App Store readiness](native-product.md), and [device matrix and launch scorecard](native-device-plan.md).

The native catalog reads the same files under `data/courses` and offers Nevel Meade Blue and the four verified Long Run tees. The PWA keeps stock distances in `data/player.json`. `results.js` owns score validation, counted totals and active-hole progression. `memory.js` manages round snapshots, legacy recovery and history. `caddie-context.js` uses the saved active hole and recorded results for the PWA advice handoff. Core PWA tests passed before the port.

All 16 PWA test suites passed on Windows in Edge. The macOS checks passed the Swift package, the shared PWA export fixture and the unsigned simulator build with its embedded Watch bundle. The draft also includes separate iPhone interaction and paired-Watch transport tests. Check the latest run results in [draft PR #23](https://github.com/jsantana331-blip/golf-caddie/pull/23).

Resume with a signed iPhone and Watch. Use the device matrix to test system dictation, first audible useful reply, lock state, degraded service, loss of connection and interruption. The next shippable milestone is a signed on-course TestFlight loop on both supported courses. It requires an owner-managed Apple Developer team and bundle IDs, paired devices, and a Caddie backend for live grounded advice. Record the iPhone and Watch timing diagnostics alongside an independent audible timing sample. The spike uses no cloud AI or production credentials.
