# Native Caddie pilot

The iPhone and companion Watch sources live here. The root PWA remains the deployed pilot. Course JSON is bundled from the existing catalog at build time, so scoring and course selection can run offline. The web bag lists stock distances. Enter measured carry ranges separately in the native pilot.

## Run on a Mac

1. Install Xcode with iOS 17+ and watchOS 10+ platform support and install XcodeGen. From this directory run `xcodegen generate`, then open `Caddie.xcodeproj`.
2. Build the Caddie scheme first in an iPhone simulator. For pairing, use a paired simulator or an installed iPhone and Watch. Replace the placeholder bundle IDs with owner-managed IDs, set the matching Watch companion ID, and select the same team for both targets.
3. Start Nevel Meade / Blue or a verified Long Run tee. Enter strokes, optionally enter zero penalties, and tap Save score. Tap Next hole to advance a scored active hole. Force quit, reopen, and tap Resume. Finish a partial round and verify the empty holes and explicit zero in history.
4. Under Bag carry ranges save a measured 142–150 yard range for an 8i. In the active hole enter a confirmed 145-yard carry, fairway lie and a clear target. Type or record “What club should I hit?” Watch dictation uses the system keyboard. Tap Ask on the device that should play the response. Clear one fact and repeat to trigger a clarification.
5. Finish a round with recorded putting or penalty data, complete the practice drill and log the number of successes. Start another round and check for the previous practice focus. After finishing it, open the new history entry and compare the recorded-hole denominators.

## Automated checks

Run `swift test` from this directory. For the cross-runtime migration case use the real PWA download as the fixture. From the repository root, with Playwright and Edge available, run:

```sh
export CADDIE_PARITY_OUTPUT="$(mktemp)"
node --test tests/scorecard-backup-browser.test.cjs
swift test --package-path native
```

The Native pilot GitHub workflow runs the Swift and export checks, builds the unsigned simulator bundle, and exercises score entry, resume, simulated text advice, and practice in the iPhone simulator. To try the paired simulator transport separately on a Mac with matching iOS and watchOS runtimes, build the Caddie scheme to `native/DerivedData`, then run `bash paired-simulator-test.sh` from this directory. The script creates an isolated simulated pair and checks for a phone clarification from the Watch app. Use signed physical devices for real dictation, radio recovery, lock-state behavior and audible timing.

## Transfer a scorecard

Open the installed PWA on its original origin and path, then open Round history and choose Export scorecard backup. Confirm and save the JSON to Files. In Caddie choose Import PWA scorecards, select the file, inspect new and duplicate counts, and confirm. Existing native records win by stable round ID. Finish the native active round and re-import if an unrelated web active round was skipped. Keep the original PWA installed and retain the backup until recovered history and active play are verified.

An installed PWA has origin, profile, and pathname-specific storage. The native app cannot read it directly, and separate Safari or Home Screen contexts may contain different records. The exporter reads saved schema-3 memory on the same installation. The existing legacy upgrade runs first, copying the old record into schema 3 while retaining the legacy key. Older plain-text coach reports remain human-readable and require manual recovery. The native projection keeps scorekeeping fields and retains the exact import file locally for fuller recovery. Removing the app removes its local copy. Transfer files can contain private notes and bag data. This pilot processes phone speech on-device and sends only the Watch question and reply over WatchConnectivity. The Watch system dictation path follows the device’s dictation settings. The app sends no data to an AI provider.

## Advice boundary

The pilot provider is deterministic and answers club questions using user-confirmed facts. It has no free-form model, live weather, photo upload, or provider credentials. The phone checks restricted play for every paired request and synchronizes the current capability to Watch so it can cancel outstanding speech when restriction changes. The phone owns the active shot facts. A production adapter should call an authenticated Caddie backend. The backend must enforce account entitlement, trusted round capability, consent, input provenance and media limits before calling a model provider. Reject live advice requests when capability is restricted or unknown. Keep vendor keys only in server secret storage and keep personal payloads out of logs.
