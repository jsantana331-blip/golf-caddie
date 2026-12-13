# Native Caddie checkpoint

Base: remote main and latest GitHub Pages deployment both reported `23d138652f168d5e5e6723d4b6a2a10a5e96de0a`. Work branch: `codex/native-caddie-foundation`. No changes have been merged or released.

The branch adds course and tee selection, offline score persistence and active-hole resume, partial history, a versioned PWA JSON transfer, deterministic advice, on-device speech input with a text alternative, and a paired Watch message/reply spike. It also adds a measured carry bag and local practice plans with recorded outcomes and next-round carry-forward. Native storage writes a candidate atomically before replacing the visible store. Imported rounds preserve the PWA scorecard fields and original backup data. Stock yardages are separate from measured carry. Advice uses confirmed carry, a supported lie and a player-confirmed target. Weather, miss history and photo metadata are modeled for later adapters. Restricted play is enforced by the phone and service boundary.

Start with [native setup and migration](../native/README.md), [product scope and App Store readiness](native-product.md), and [device matrix and launch scorecard](native-device-plan.md). PWA inventory: `results.js` owns score validation, partial totals and progression, `memory.js` owns snapshot/legacy/history, and `caddie-context.js` owns active-hole handoff. Core PWA tests passed before implementing the port.

All 16 PWA test suites passed on Windows in Edge. The first macOS run passed the Swift package, the shared PWA export fixture and unsigned iPhone simulator build with paired Watch bundle. Check the latest commit's status in [draft PR #23](https://github.com/jsantana331-blip/golf-caddie/pull/23).

Resume with a signed iPhone and Watch. Use the device matrix to test system dictation, first audible useful reply, lock state, degraded service, loss of connection and interruption. The next shippable milestone is a signed on-course TestFlight loop on both supported courses. It requires Apple Developer signing, paired devices, and a Caddie backend for live grounded advice. The spike uses no cloud AI or production credentials.
