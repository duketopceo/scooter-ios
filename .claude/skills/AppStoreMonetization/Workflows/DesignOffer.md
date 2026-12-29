# Design or Review an Offer

Ground every recommendation in the app's real value, real costs, and real App Store Connect state.

## Step 0 — Sufficiency Check

1. Read this repo's monetization docs, StoreKit config, paywall views, and current App Store Connect products if available.
2. Separate live, planned, and absent offers. Never describe a planned product as live.
3. If a price or product decision is not in the repo, mark it as an owner decision rather than inventing it.

## Step 1 — Map value and cost

1. What does the user get for free?
2. What recurring cost does the app incur: server, storage, AI, support, content?
3. Which features have ongoing value versus a one-time unlock?
4. What must never be locked: the user's existing data, export, deletion, safety controls, or core utility promised in the listing.

## Step 2 — Choose the Apple model

Use Apple's named models: Free, Freemium, Paid, or Paymium. Pick IAP types deliberately: consumable, non-consumable, auto-renewable, or non-renewing.

- Recurring service or cloud/AI cost can support an auto-renewable subscription.
- One-time utility or hardware companion usually fits Paid or a non-consumable unlock.
- Do not attach a subscription to a local-only tool with no ongoing value.

## Step 3 — Draft the offer

1. Write the exact free boundary and paid boundary.
2. Name the subscription group and plan levels. Keep upgrades and downgrades in one group when they are tiers of the same service.
3. Decide monthly, annual, and optional lifetime only with a cost model. Annual should be a clear discount off annualized monthly.
4. Add a trial only as a test hypothesis. State duration, post-trial price, and the primary metric.
5. For AI-heavy apps, model allowance first, then optional consumable credits if overage is real.
6. Check eligibility and operations for introductory offers, offer codes, win-back offers, and retention messages.

## Step 4 — Paywall contract

- Show product name, duration, full renewal price, trial length, post-trial price, and what unlocks.
- Link Terms of Use and Privacy Policy in the app and in App Store Connect metadata.
- Provide Restore Purchases and a Manage Subscriptions path.
- No fake countdowns, hidden annual plan, preselected expensive plan, or confusing button copy.
- Use StoreKit 2 verified transactions; handle purchase, restore, renewal, expiry, grace period, and revocation.
- The server entitlement and StoreKit entitlement must agree; do not grant from an unverified client flag.

## Step 5 — Experiment plan

One variable per test: price, trial length, plan mix, paywall timing, or copy. Define primary metric (for example install-to-paid or trial-to-paid), guardrail metrics (refund rate, cancellation, support load), sample window, and stopping rule.

## Step 6 — Repo-specific recommendation

- Recommended model: paid up front or free with a one-time non-consumable Pro unlock. No subscription.
- If free, keep scan/connect/live dashboard useful and put optional ride history/export or advanced trip views behind the one-time unlock only if the owner approves.
- Avoid consumables and weekly plans. There is no ongoing service to renew.
- Price should be tested against comparable utility apps and App Store tiers; do not invent a final number in code or metadata.
- Keep all safety and experimental disclosures visible regardless of payment state.

## Step 7 — Evidence check

Read current external benchmarks only when needed and cite the source inline. RevenueCat 2026 reports 115,000+ apps and $16B tracked revenue: hard paywalls converted 10.7% vs 2.1% for freemium at D35, while year-one retention was similar; 55% of 3-day trial cancellations occurred on Day 0; 17+ day trials converted 42.5% vs 25.5% for short trials; AI apps earned 41% more per payer but churned 30% faster. Adapty 2026 reports 16,000+ apps and $3B revenue: weekly plans were 55.6% of revenue, install-to-trial 11.2%, trial-to-paid 27.8%, and top 10% of apps captured 94.5% of subscription revenue. Treat both as vendor datasets, not guarantees.

## Output

Return: current truth, recommended model, exact offer, paywall compliance gaps, experiment plan, and open owner decisions.
