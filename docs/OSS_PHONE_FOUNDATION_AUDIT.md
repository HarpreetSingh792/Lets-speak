# CallMind Open-Source Phone Foundation Audit

**Status:** Source audit / migration proposal. No production code has been copied or replaced.

## Repositories reviewed

- CallMind: https://github.com/HarpreetSingh792/Lets-speak
- One Dialer: https://github.com/syedarhamraza/one-dialer
- CallGuard: https://github.com/heyaibi/callguard (the repository is also reachable through the al-shukran/callguard URL)

## Executive recommendation

Use One Dialer as the leading candidate for the Android phone application foundation, and use CallGuard as the reference/implementation source for caller identity, screening, local spam scoring, and WhatsApp notification cards. Keep CallMind's recording library and AI workspace as a separate feature area inside the final app.

Do not merge the repositories wholesale. One Dialer and CallMind are both Flutter + native Android applications, but their application IDs, package namespaces, dependencies, UI architecture, Android manifests, Telecom services, and call-state models differ. CallGuard is a native Kotlin/Compose app with a different application architecture. Integrate bounded capabilities and domain logic, not a second default dialer.

## Current CallMind state

- The default branch is `main` at the time of this audit.
- The mobile client is in `apps/mobile`, using Flutter and a small dependency set.
- The current README describes the product as conversation intelligence first and states that call detection and audio capture are separate capabilities.
- The main branch includes the Samsung-style incoming-call work from PR #13.
- PR #14 remains open: Telecom CallEndpoint routing, Bluetooth state/control, and proximity handling.
- PR #15 remains open: call termination lifecycle, proximity ownership, Bluetooth control, and in-call keypad changes. It is stacked on PR #14 and must be reviewed together with it.
- PR #14 and PR #15 require CI and physical-device verification. Do not discard these changes; compare them against One Dialer's Telecom implementation and preserve any fixes not already solved upstream.

## One Dialer assessment

One Dialer is the strongest candidate for the phone foundation because it already implements a full Android default dialer through Flutter plus a Kotlin Telecom layer. Its documented feature surface includes incoming/outgoing/waiting calls, call state, hold/swap/merge, mute, DTMF, audio endpoint routing, contacts, recents, T9, dual SIM, call screening/blocking, and lock-screen call UI.

Important architectural details:
- Android-only, minimum API 29, compile SDK 37.
- Uses the Android Telecom framework and an `InCallService` rather than launching an external phone app for calls.
- Runs a main Flutter engine and a pre-warmed call-screen Flutter engine sharing call state.
- Has substantial settings, UI, localization, diagnostics, and test infrastructure.
- It has its own package/application identifiers. All identifiers, labels, icons, signing configuration, deep links, notification channels, and service declarations must be reviewed before adopting it.
- Its current UI/design language is not CallMind's existing emerald glass system. Preserve CallMind's product design direction rather than blindly importing its visual theme.

### One Dialer licensing gate

One Dialer is GPL-3.0. Its README and trademark notice explicitly exclude the One Dialer name, logo, and icons from the GPL grant. A redistributed modified derivative that incorporates its code must satisfy the applicable GPL-3.0 obligations, including corresponding source and notices. The existing CallMind repository currently has no declared repository licence. Before copying One Dialer source into CallMind or publishing an APK, the owner must choose and document a compatible distribution/licensing strategy. Do not remove upstream copyright or licence notices. This is a release gate, not a reason to delay source analysis.

## CallGuard assessment

CallGuard is a native Kotlin/Jetpack Compose Android application and is not a drop-in Flutter package. Its domain boundaries are useful and well documented:

- `identity`: ordered caller-name resolution with source labels and confidence.
- `contacts`: local phonebook lookup.
- `screening`: Android `CallScreeningService` decision policy and allow/block behavior.
- `spam`: local spam classification/scoring.
- `data`: local persistence and bundled business/spam seed data.
- `bridge`: WhatsApp/WhatsApp Business notification listener, parser, and caller card overlay.

The documented identity chain prefers carrier CNAP, then local contacts, then optional additional contact sources, locally learned app-profile names, cached/bundled names, and opt-in online lookup. We should expose the source and confidence rather than displaying an unexplained name.

The WhatsApp bridge is notification-based. It can only interpret notifications that Android delivers and whose format the parser recognizes. It cannot access WhatsApp's private Telecom call state, audio, or answer/decline controls. It must be user-enabled through notification access; overlay permission is a separate optional permission. The bridge should have a heads-up notification fallback when overlays are unavailable.

CallGuard is Apache-2.0. If its code is copied, retain the licence, copyright notices, and any applicable NOTICE/attribution material. Audit dependency licences as well.

## Proposed target architecture

1. **CallMind Flutter shell**
   - Keep one application and one navigation shell.
   - Tabs: Phone, Caller ID / Protection, and AI Workspace.
   - Keep CallMind branding and emerald glass UI.
   - Phone and caller intelligence should share one authoritative native call-state stream; do not run competing dialer services.

2. **Phone engine (One Dialer-derived or carefully adapted)**
   - Android Telecom `InCallService`, default-dialer role, call lifecycle, dual SIM, audio endpoints, contacts, recents, DTMF, and lock-screen UI.
   - Reconcile One Dialer's state model with CallMind's existing PR #14/#15 work before migration.
   - Keep the call-control UI responsive when the main app is closed.

3. **Caller intelligence (CallGuard-derived)**
   - Ordered identity resolution: trusted carrier CNAP when available, saved contacts, explicitly enabled local learned names, then bundled local business/spam data.
   - Attach source and confidence to every resolved identity.
   - Store learned names locally; provide controls to correct, disable, or delete them.
   - Local spam scoring with explainable factors, allow/block lists, and conservative screening defaults.
   - WhatsApp notification bridge isolated from SIM Telecom call services.

4. **AI Workspace (existing CallMind product area)**
   - Separate tab for recordings, transcript, summaries, notes, and insights.
   - Preserve app-private local-first recording storage.
   - No upload without explicit user consent. Auto mode must not silently upload old Manual-mode recordings.
   - Never imply call detection grants audio capture. If there is no supported direct audio source, show **Recording unsupported**; no speakerphone workaround.

## Migration plan

### Phase 0 — finish the source and licence audit
- Compare One Dialer's `InCallService`, Telecom state model, audio routing, permissions, notification handling, contacts, recents, and tests against CallMind PR #14/#15.
- Identify the exact files and dependencies needed; do not copy unrelated settings, analytics, billing, vault, recorder, or visual systems.
- Record every copied/adapted file and its upstream commit, licence, and modification notice.
- Resolve the GPL-3.0 distribution decision before code is brought into the CallMind application.

### Phase 1 — establish the phone foundation in isolation
- Build the selected One Dialer baseline without CallGuard and without AI changes.
- Change branding, application ID, Kotlin namespace, channel IDs, notification resources, and deep links consistently.
- Run upstream tests and build an APK before migrating any CallMind features.
- Validate default dialer role, incoming/outgoing calls, remote hang-up, hold, mute, DTMF, dual SIM, Bluetooth, earpiece, speaker, proximity, and lock-screen behavior on the Samsung Android 16 test device.

### Phase 2 — port caller intelligence
- Port the identity resolver and local data model first.
- Add CNAP parsing/validation, contact lookup, learned-name persistence, source/confidence display, and unit tests.
- Add spam scoring and allow/block policies with deterministic tests.
- Add WhatsApp notification access and caller cards as an optional bridge; test notification formats and permission revocation.

### Phase 3 — restore CallMind AI workspace
- Port the existing local recording library into a separate AI Workspace tab.
- Preserve local-first storage and explicit upload consent invariants.
- Keep call recording support status independent from caller identification and call detection.

### Phase 4 — integration and release validation
- Run Flutter analysis and tests, Kotlin unit tests, Android lint, debug/release builds, and available integration tests.
- Verify every supported call state and permission transition on the physical Samsung Android 16 device.
- Verify no duplicate ringing, no stale incoming UI after remote hang-up, no false Bluetooth availability, and no proximity lock outside an active earpiece call.
- Verify notification access/overlay revocation and graceful fallbacks.
- Do not merge until all required CI is green; do not claim physical-device behavior was verified unless it was actually tested.

## Non-goals and hard constraints

- No attempt to access WhatsApp private APIs or private call audio.
- No speakerphone/microphone workaround for unsupported call recording.
- No universal caller-ID guarantee: CNAP depends on carrier/network delivery; local learned data only knows numbers previously observed.
- No cloud caller database or upload of contacts/call logs by default.
- No automatic SMS app takeover in the first integration milestone.
- No wholesale replacement of CallMind's AI/recording workspace.
- No merge, deletion, or force-push of the existing PR #14/#15 branches as part of this audit.

## References

- One Dialer source: https://github.com/syedarhamraza/one-dialer
- One Dialer agent/architecture guide: https://github.com/syedarhamraza/one-dialer/blob/main/AGENTS.md
- CallGuard source: https://github.com/heyaibi/callguard
- CallGuard caller identity design: https://github.com/heyaibi/callguard/blob/master/docs/explanation/caller-identity.md
- CallGuard WhatsApp bridge design: https://github.com/heyaibi/callguard/blob/master/docs/explanation/app-bridge.md
- CallMind PR #13: https://github.com/HarpreetSingh792/Lets-speak/pull/13
- CallMind PR #14: https://github.com/HarpreetSingh792/Lets-speak/pull/14
- CallMind PR #15: https://github.com/HarpreetSingh792/Lets-speak/pull/15


## File-level findings from the first implementation comparison

### Call lifecycle

CallMind's current `CallMindInCallService` keeps a single `active: Call?`, registers one callback, publishes a small state map to Flutter, and opens `CallControlActivity`. It performs a direct contact lookup for the call screen. This is a useful prototype but is much smaller than the call model needed for call waiting, conferences, multiple simultaneous Telecom calls, late callbacks, and robust ended-call cleanup.

One Dialer's `CallManager` is a stronger model:
- Maintains a stable ID for each Telecom `Call` and a single source of truth for current calls.
- Tracks each call's last state, parent/conference relationship, and disconnect lifecycle.
- Handles stale disconnected calls that remain in Telecom's list and prevents an old call from being mistaken for a new ringing call.
- Publishes a structured snapshot of calls and audio state to Flutter.
- Keeps call notifications, proximity handling, call log updates, and the Flutter call screen synchronized from the service.

This is the highest-value phone-engine component to evaluate for adoption. PR #14/#15 should be compared against it rather than automatically discarded: CallMind's PRs may contain targeted fixes for the specific S22 Ultra/Android 16 bugs already observed.

### Carrier and contact identity

One Dialer already has a native `NetworkNames` implementation. It reads `Call.Details.callerDisplayName`, validates caller presentation, persists carrier-provided names locally, and combines them with Android's contact display name. Its current display helper gives saved contacts precedence over the carrier CNAP name.

CallGuard goes further with an explicit identity-source chain and source/confidence metadata. Its documented policy puts CNAP first, then local contacts, then optional contact sources and learned names. This policy difference must be resolved deliberately. Proposed CallMind behavior:
- If a number is saved, show the user's saved contact name as the primary label.
- If it is not saved and Telecom provides an allowed CNAP name, show that carrier-provided name with a **Carrier** source label.
- Otherwise use enabled local learned names and bundled local business data, each with its own source label.
- Never treat an absent, restricted, or withheld CNAP value as an identity.

This preserves the user's own contact naming while still surfacing carrier identity for unknown callers. The resolution result should include `displayName`, `source`, and `confidence`, and should be unit-tested.

### WhatsApp bridge

CallGuard's App Bridge is intentionally separate from Telecom. It listens to notifications for supported WhatsApp packages, verifies the installed package signing certificate, parses call notifications off the main thread, deduplicates repeated notification updates, and displays a caller card only when the notification contains a supported number and call signal.

This is a useful isolated Kotlin module. Its documented limits are important: no notification means no card; saved WhatsApp contacts may expose no number; group calls and changed notification formats may not parse; it cannot answer, decline, or capture WhatsApp call audio. Overlay permission can be refused, so a notification fallback is required.

### Integration decision

The source comparison supports a **One Dialer-derived Android phone core plus CallGuard-derived identity/screening/bridge modules**. It does not support merging both apps' complete UI or service layers. One Dialer's native Telecom service and CallGuard's default-dialer service must never coexist in the same installed CallMind application. The CallGuard modules to adapt are bounded domain components, not its competing `InCallService`, default dialer UI, SMS app, or navigation shell.
