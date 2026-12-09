# Lifetime Premium setup

Product ID: `premium_lifetime`. Type: one-time non-consumable. Purchase option: **Buy** (for example, ID `lifetime`). Set the US price to **USD 5.00**. The app displays the price provided by the store. Premium removes both Android ad placements and unlocks the Ocean, Sorbet and Arcade palettes in Settings.

## Android: Google Play, no custom server

1. Create and activate the one-time product in Google Play Console with the exact ID above.
2. Build the updated version from `App` using `flutter build appbundle --release`. Android does not require `PREMIUM_VERIFY_URL`, server hosting or Play API credentials. An older build with the HTTPS gate must be replaced.
3. Upload the new bundle, preferably to internal testing first, and install it through Google Play on a license tester account. Verify buying, pending payments, restoration and ad suppression before rollout.

The app checks the Play Billing response for the expected product and package, a purchase token and the purchased state. It saves the entitlement locally and acknowledges completed purchases with Google Play Billing. It rechecks Play ownership at startup and on resume, retaining the last known entitlement when the query fails. Restore purchases is available in Settings. This is client-side validation; Google's recommended backend provides stronger fraud protection and server-side refund notifications.

## iOS only: HTTPS verification

Create the corresponding App Store Connect non-consumable. Deploy `App/tool/premium_verifier.py` using `premium_verifier_requirements.txt` behind HTTPS, with `APPLE_ROOT_CERT_PATHS` and `APPLE_APP_ID` configured. Use `ALLOW_APPLE_SANDBOX=1` only on a separate test deployment. Pass `--dart-define=PREMIUM_VERIFY_URL=https://YOUR-HOST/verify` to the iOS build. The iOS buy/restore flow remains disabled without the configured endpoint. StoreKit 2 uses signed transactions; the iOS 14 StoreKit 1 fallback uses the legacy receipt endpoint.

References: [Google Play Billing integration](https://developer.android.com/google/play/billing/integrate), [Play fraud protection recommendations](https://developer.android.com/google/play/billing/security), [Apple price setup](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-a-price-for-an-in-app-purchase/), and [Apple signed transaction verification](https://github.com/apple/app-store-server-library-python).
