import Flutter
import StoreKit

/// StoreKit 2 verifies the signed transactions on this device. No receipt server.
@MainActor
final class LifetimeStore {
  private let channel: FlutterMethodChannel
  private let productID: String
  private let firstPaidBuild: Int
  private var product: Product?
  private var updates: Task<Void, Never>?

  init(messenger: FlutterBinaryMessenger, firstPaidBuild: Int) {
    self.firstPaidBuild = firstPaidBuild
    productID = (Bundle.main.bundleIdentifier ?? "") + ".premium_lifetime"
    channel = FlutterMethodChannel(name: "ios/lifetime", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      Task { @MainActor in
        guard let self else { result(FlutterMethodNotImplemented); return }
        do {
          switch call.method {
          case "access": result(await self.hasAccess())
          case "price":
            self.product = try await Product.products(for: [self.productID]).first {
              $0.id == self.productID && $0.type == .nonConsumable
            }
            result(self.product?.displayPrice)
          case "buy": result(try await self.buy())
          case "restore":
            try await AppStore.sync()
            result(await self.hasAccess())
          default: result(FlutterMethodNotImplemented)
          }
        } catch {
          result(FlutterError(code: "store_unavailable", message: nil, details: nil))
        }
      }
    }
    updates = Task { [weak self] in
      for await update in Transaction.updates {
        guard let self, !Task.isCancelled else { return }
        guard case .verified(let transaction) = update, self.matches(transaction) else { continue }
        // Includes Ask to Buy approvals, purchases on other devices and refunds.
        self.channel.invokeMethod("changed", arguments: nil)
        await transaction.finish()
      }
    }
  }

  deinit { updates?.cancel() }

  private func matches(_ transaction: Transaction) -> Bool {
    transaction.productID == productID && transaction.productType == .nonConsumable
      && transaction.appBundleID == Bundle.main.bundleIdentifier
  }

  private func hasAccess() async -> Bool {
    for await item in Transaction.currentEntitlements {
      if case .verified(let transaction) = item, matches(transaction),
        transaction.revocationDate == nil {
        return true
      }
    }
    // Old iOS versions wrote this key. The paid build never writes it.
    if UserDefaults.standard.bool(forKey: "flutter.welcome_v1_complete") { return true }
    // Recognize an earlier download even after reinstalling. The sandbox always
    // reports a synthetic original version and must exercise the purchase flow.
    if #available(iOS 16.0, *),
      case .verified(let app) = try? await AppTransaction.shared,
      app.environment == .production, app.bundleID == Bundle.main.bundleIdentifier,
      let original = Int(app.originalAppVersion), original > 0, original < firstPaidBuild {
      return true
    }
    return false
  }

  private func buy() async throws -> String {
    if await hasAccess() { return "owned" }
    guard let product, AppStore.canMakePayments else { return "unavailable" }
    switch try await product.purchase() {
    case .success(.verified(let transaction)):
      guard matches(transaction), transaction.revocationDate == nil else { return "unverified" }
      await transaction.finish()
      return "owned"
    case .success(.unverified): return "unverified"
    case .userCancelled: return "cancelled"
    case .pending: return "pending"
    @unknown default: return "unavailable"
    }
  }
}
