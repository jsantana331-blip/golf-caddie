# Caddie product brief and release plan

Caddie helps golfers decide on their next shot, practice a weakness that costs strokes, and see how subsequent rounds change. Begin with golfers playing the two verified pilot courses. The product loop is one grounded shot decision in play, one actionable drill after the round, and a follow-up in a later round. Retain local scoring even when every network-dependent capability is down.

## Paid App Store go-live

- Native iPhone round and bag management, partial and complete scorecards, history, carry ranges and recorded misses. Publish handicap trends only from eligible data and a vetted calculation or authorized source.
- Short grounded text and voice on iPhone. Offer an optional shot photo after contextual permission and explicit sharing consent. Show the weather source, observation or forecast validity, and how old the data is.
- Watch push-to-talk with paired-phone replies, retry, cancellation, and an explicit disconnected state. Keep replies to a club, target, and reason when confidence permits, or one clarification.
- Practice priority, drill, dosage, success criterion and follow-through. Show later results with comparable denominators and sample size.
- One monthly StoreKit subscription. Support purchase, restore, management, verified renewal and expiration, revocation, refunds and pending states. Cache bounded verified entitlements so local scoring works offline and paid calls require current entitlement.
- Restricted play, privacy and consent, deletion, retention, support, production monitoring and an operator kill switch for online advice/media. Keep scorecards accessible during service incidents.
- Post-launch scope includes broader course coverage, richer handicap integrations and longitudinal swing coaching. Consider an opt-in swing-video beta only after evidence, processing cost and privacy pass. Require coach-reviewed clips, known camera angles, refusal for poor capture, one observable cue, one drill and comparison against a follow-up clip.

## Backward roadmap

| Milestone | Exit evidence | Dependencies |
| --- | --- | --- |
| Paid release | Signed release candidate passed real iPhone and Watch TestFlight scorecard. Review has a reproducible demo, functioning purchase product and available backend. Support and rollback rehearsed. | Apple Developer Program, App Store Connect roles, signed devices, backend operation, authorized pricing and submission |
| Release candidate | Subscription sandbox and TestFlight lifecycle pass, privacy disclosures match observed data flow, and margins work with measured usage by feature. | StoreKit configuration, test accounts, vendor terms, owner budget |
| On-course TestFlight | On both verified courses start a round, ask a grounded question, score through loss of signal, finish, receive a practice plan, record practice, and see its reference at the next round. Cover real weather, weak service, Watch reachability and optional photo. | Mac/Xcode, signing, paired hardware, consented testers, weather and model adapters |
| First native milestone | Course and tee, offline score, partial history and active-hole resume. Explicit PWA transfer with duplicate protection. Simulated iPhone advice with speech and a paired Watch transport spike. | Mac for native builds, paired hardware for integration measurements. Simulated turns require no keys. |

## Rules and grounded advice

Restricted play disables interpreted club and target advice at the phone and server boundaries. Rule 4.3 addresses getting a recommended line or club from a device and limits some weather measurements. Rule 10.2 governs asking for and giving advice. Committees may adopt Model Local Rule G-5, which restricts electronic distance information. Confirm the competition's Local Rules and review all exposed information before making any compliance claims. [Rule 4](https://www.randa.org/en/rog/the-rules-of-golf/rule-4) · [Rule 10](https://www.randa.org/en/rog/the-rules-of-golf/rule-10) · [Model Local Rules](https://www.randa.org/rog/committee-procedures/8)

## App Store readiness

- [ ] Validate required Xcode/SDK versions, bundle IDs, signing teams, companion embedding, provisioning, deployment targets, build numbers, entitlement settings and distribution archive.
- [ ] Set up internal and external TestFlight cohorts, review beta notes, consent before collecting pilot evidence, and capture the signed device matrix.
- [ ] Attach the monthly product, verify purchase and restore in sandbox and TestFlight, provide management and pricing terms, and exercise user churn, expiry, renewals, revocation and offline entitlement.
- [ ] Publish privacy policy and support URL, complete App Privacy and any required manifests, and reconcile microphone, speech, photos, telemetry and provider usage with actual behavior. Obtain explicit permission before sharing personal data with third-party AI. Exercise access, export, retention and deletion including vendor copies.
- [ ] Supply screenshots and metadata, contact information, reviewer access or full demo mode, purchase instructions, paired-Watch and restricted-play steps, supported courses, and example scorecard/shot data. Keep the review backend available.
- [ ] Set up crash, latency, recommendation quality and spending monitors with named owners. Rehearse disabling online advice and media independently, recovering last-good backend behavior and shipping an expedited fix if needed. Verify scorecards survive schema upgrades and degraded service.
- [ ] Get owner authorization for spend, use of production credentials, merge, submission and public release. Record release controls and who can operate them. [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

## Data lifecycle to finalize before TestFlight

Keep scoring local by default. For each online turn record only consented fields required to answer, then enforce retention server-side. Proposed starting policy is no retained raw voice by Caddie, transient processing of shot photos, delete raw uploaded clips on request or within a published expiry, and let the user delete retained notes, feedback and derived media. Agree vendor retention and regional terms before enabling uploads. Give users an in-context disclosure, a refusal path and text scoring or advice entry without media sharing. Avoid photo/video metadata and precise location unless needed for the feature.
