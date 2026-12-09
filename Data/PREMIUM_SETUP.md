# Lifetime Premium setup

Product ID: `premium_lifetime`. Type: one-time non-consumable. Purchase option: **Buy** (for example, ID `lifetime`). Set the US price to **USD 5.00**. The app displays the price provided by the store. Premium removes both Android ad placements and unlocks the Ocean, Sorbet and Arcade palettes in Settings.

## Android: Google Play, no custom server

1. Create and activate the one-time product in Google Play Console with the exact ID above.
2. Build the updated version from `App` using `flutter build appbundle --release`. Android does not require `PREMIUM_VERIFY_URL`, server hosting or Play API credentials. An older build with the HTTPS gate must be replaced.
3. Upload the new bundle, preferably to internal testing first, and install it through Google Play on a license tester account. Verify buying, pending payments, restoration and ad suppression before rollout.

The app checks the Play Billing response for the expected product and package, a purchase token and the purchased state. It saves the entitlement locally and acknowledges completed purchases with Google Play Billing. It rechecks Play ownership at startup and on resume, retaining the last known entitlement when the query fails. Restore purchases is available in Settings. This is client-side validation; Google's recommended backend provides stronger fraud protection and server-side refund notifications.

## iPhone

The iPhone build includes the solver, practice and lessons without ads or in-app purchases. The verifier under `App/tool` is retained for reference and is not used by the app.

References: [Google Play Billing integration](https://developer.android.com/google/play/billing/integrate) and [Play fraud protection recommendations](https://developer.android.com/google/play/billing/security).
