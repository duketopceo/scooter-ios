# App Store Submission Audit

Produce a triage-ready audit. Do not submit, upload, or change App Store Connect metadata unless explicitly asked.

## Step 0 — Sufficiency Check

1. Read the repo's App Store docs, review notes, privacy manifest, entitlements, Info.plist, StoreKit config, and current build status.
2. If App Store Connect access is absent, mark live metadata checks as UNVERIFIED and use repo evidence only.
3. Never invent live product IDs, URLs, reviewer credentials, or approval status.

## Step 1 — App completeness (Guideline 2.1)

- App launches on a clean install, without crashes.
- All controls work; no dead ends, placeholders, mock data, fake buttons, or visible TODOs.
- Support, privacy, and terms URLs load.
- Demo account or demo mode is provided if the app has sign-in.
- IAP products are visible, functional, and reviewable; review notes explain any hidden trigger.
- No beta/trial framing that belongs in TestFlight.

## Step 2 — Metadata and ASO (Guidelines 2.3, 2.3.3)

- App name, subtitle, keywords, promotional text, description, and What's New are accurate and within App Store Connect limits. Validate character counts before upload.
- Screenshots show the app in use and match the shipped UI. Use clear captions; the researched TimBroddin ASO skill reports caption OCR indexing and says to optimize captions, but verify current ASC guidance.
- Do not claim features, awards, accuracy, or integrations that the build does not prove.
- State unofficial status where the app relies on a third-party service or hardware.
- Show pricing only after products are live and the paywall matches.

## Step 3 — Privacy and permissions (Guideline 5.1)

- Privacy policy link exists in App Store Connect and in the app.
- Purpose strings exist for every permission and match actual use.
- `PrivacyInfo.xcprivacy` covers required-reason APIs and collected data.
- Account creation apps provide account deletion in the app.
- Sign in with Apple is offered when equivalent third-party sign-in is offered.
- Health data: no advertising, no sale, no unauthorized third-party disclosure (5.1.3).
- AI features disclose when data leaves the device and to what class of provider.

## Step 4 — Subscriptions and IAP (Guidelines 3.1.1, 3.1.2)

- Digital unlocks use in-app purchase, not external license keys or payment links unless a valid exception applies.
- Auto-renewable subscription provides ongoing value, lasts at least seven days, and works across devices.
- Paywall states product, period, renewal price, trial terms, trial end price, content, Terms, Privacy, Restore, and Manage Subscriptions.
- StoreKit 2 verifies transactions and updates entitlements on purchase, restore, renewal, expiry, and refund.
- No dark patterns, bait-and-switch, or hidden recurring charge.

## Step 5 — Repo-specific checks

- Verify the app is useful without a connected scooter or provide reviewer instructions that are honest about hardware needs.
- Verify no fake controls, no hidden reset/unbind command, and no destructive command on disconnect.
- Verify Location is requested only when starting a ride.
- Verify experimental labels and independent-project disclaimer are present in the app and listing.

## Step 6 — Build and device evidence

Use `IOSSimulatorQA` to run build, unit, and Simulator checks. Mark hardware, BLE, HealthKit, TestFlight upload, and signed archive checks separately. Never mark a skipped check as PASS.

## Step 7 — Report

Use a table: Area | Status PASS/WARN/FAIL/UNVERIFIED | Evidence (path:line or URL) | Required fix. Put blockers first. Include exact commands run and their outcomes. Do not say "ready to submit" unless every blocker is resolved and the signed build was verified.

## Repo Notes

- No account exists; do not add a fake login just for review. Provide clear review notes describing hardware requirements.
- A reviewer may not own the scooter. Provide demo mode or a detailed hardware/review video explanation only if it does not fake controls; never ship fake buttons.
- Bluetooth and Location purpose strings must be specific. Location is only for ride maps.
- Independent-project and protocol-recovery disclaimers are required; do not imply affiliation with HopCycle or Voltix.
- Experimental lock/unlock and control features need explicit review notes and safe failure states.
