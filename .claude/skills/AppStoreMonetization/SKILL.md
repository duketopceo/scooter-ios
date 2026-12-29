---
name: AppStoreMonetization
description: Choose and review App Store business models, paywall offers, subscriptions, trials, and pricing experiments for this app. USE WHEN monetization, paywall, StoreKit, pricing, subscription, trial, credits, or revenue. NOT FOR App Store review metadata (use AppStoreRelease) or implementation-only UI (use SwiftUIPro).
---

# AppStoreMonetization

An offer design skill tailored to Scooter Remote.

## Voice Notification

**When executing a workflow, do BOTH:**

1. **Send voice notification**:
   ```bash
   curl -s -X POST http://localhost:31337/notify \
     -H "Content-Type: application/json" \
     -d '{"message": "Running WORKFLOWNAME in AppStoreMonetization"}' \
     > /dev/null 2>&1 &
   ```
2. **Output text notification**:
   ```
   Running **WorkflowName** in **AppStoreMonetization**...
   ```

The notification endpoint is optional outside LifeOS; a failed connection must not block the work.


## Workflow Routing

| Workflow | Trigger | File |
|----------|---------|------|
| **DesignOffer** | "design monetization", "review paywall", "pricing", "subscription", "trial", "credits" | `Workflows/DesignOffer.md` |

## Current App Truth

- No account, no cloud, no backend, no StoreKit product, and no pricing documented yet.
- Core value is a one-time hardware companion; there is no recurring server cost to justify a subscription.
- The app is a native port of a recovered protocol and carries experimental controls; claims must stay conservative.

## Gotchas

- Do not invent a live price, product ID, or entitlement. Check App Store Connect and the repo StoreKit config first.
- Auto-renewable subscriptions are allowed only for ongoing value, must last at least seven days, and must work across the user's devices. Apple App Review Guidelines 3.1.2(a).
- Digital features sold in the app must use in-app purchase. Apple App Review Guidelines 3.1.1.
- Offer codes, win-back offers, introductory offers, and retention messages are different tools with different eligibility. Do not use them interchangeably.
- Vendor benchmark reports are directional, not universal laws. RevenueCat and Adapty disagree on trial length; test your own cohorts.
- Small Business Program enrollment does not happen automatically. The Account Holder must accept the Paid Apps agreement and list associated accounts.

## Examples

**Example 1: offer review**
```
User: "Is our paywall ready to ship?"
-> Reads existing offer truth and StoreKit config
-> Checks 3.1.1/3.1.2 disclosures and entitlement behavior
-> Reports gaps before any pricing experiment
```

**Example 2: pricing experiment**
```
User: "Should we add a trial?"
-> Defines one primary metric and one variable
-> Proposes control and variant with a stopping rule
-> Lists analytics events and guardrail metrics
```

## Sources

- [Apple: Choosing a business model](https://developer.apple.com/app-store/business-models/)
- [Apple: Auto-renewable subscriptions](https://developer.apple.com/app-store/subscriptions/)
- [Apple: Small Business Program](https://developer.apple.com/app-store/small-business-program/)
- [Apple: App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [RevenueCat State of Subscription Apps 2026](https://www.revenuecat.com/state-of-subscription-apps)
- [Adapty State of In-App Subscriptions 2026](https://adapty.io/state-of-in-app-subscriptions-report/)
