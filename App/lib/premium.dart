import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

const lifetimeProduct = 'premium_lifetime';
const _verificationUrl = String.fromEnvironment('PREMIUM_VERIFY_URL');

class Premium extends ChangeNotifier {
  Premium(this.prefs);

  final SharedPreferences prefs;
  static const _key = 'premium_lifetime_verified_v1';
  StreamSubscription<List<PurchaseDetails>>? _updates;
  Future<void> _queue = Future.value();
  Timer? _timeout;
  ProductDetails? product;
  bool loading = false, busy = false, _closed = false;
  bool _restoring = false, _syncingPlay = false;
  int _playPurchaseRevision = 0;
  String? notice;

  bool get owned => prefs.getBool(_key) == true;
  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _billingConfigured =>
      _android ||
      (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.iOS &&
          _endpoint != null);
  Uri? get _endpoint {
    final uri = Uri.tryParse(_verificationUrl);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
        ? uri
        : null;
  }

  bool get canBuy => !owned && !busy && product != null;
  bool get canRestore => !busy && _billingConfigured;

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> start() async {
    if (!_billingConfigured) return;
    final store = InAppPurchase.instance;
    _updates ??= store.purchaseStream.listen((events) {
      _queue = _queue
          .then((_) async {
            for (final purchase in events) {
              await _handle(purchase);
            }
            if (events.isEmpty && _restoring)
              _end('No previous purchase was found.');
          })
          .catchError(
            (Object _) =>
                _end('The purchase could not be confirmed. Try restoring it.'),
          );
    }, onError: (Object _) => _end('The store is temporarily unavailable.'));
    unawaited(syncPlayPurchases());
    await refresh();
  }

  Future<void> refresh() async {
    if (!_billingConfigured || loading || busy) return;
    loading = true;
    _notify();
    try {
      if (!await InAppPurchase.instance.isAvailable().timeout(
        const Duration(seconds: 10),
      ))
        return;
      final response = await InAppPurchase.instance
          .queryProductDetails({lifetimeProduct})
          .timeout(const Duration(seconds: 12));
      product = response.error == null && response.productDetails.isNotEmpty
          ? response.productDetails.first
          : null;
    } catch (_) {
      product = null;
    } finally {
      loading = false;
      _notify();
    }
  }

  void _begin({bool restoring = false}) {
    busy = true;
    notice = null;
    _restoring = restoring;
    _timeout?.cancel();
    _timeout = Timer(const Duration(minutes: 2), () {
      _end('Still waiting for the store. You can restore the purchase later.');
    });
    _notify();
  }

  void _end([String? text]) {
    _timeout?.cancel();
    busy = false;
    _restoring = false;
    notice = text;
    _notify();
  }

  Future<void> buy() async {
    final offer = product;
    if (!canBuy || offer == null) return;
    _begin();
    try {
      final started = await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: offer),
      );
      if (!started && busy) _end('The purchase could not start.');
    } catch (_) {
      _end('The purchase could not start. Try again or restore it.');
    }
  }

  Future<void> restore() async {
    if (!canRestore) return;
    _begin(restoring: true);
    try {
      await InAppPurchase.instance.restorePurchases().timeout(
        const Duration(seconds: 30),
      );
    } catch (_) {
      _end('Could not restore purchases. Try again.');
    }
  }

  bool _confirmedByPlay(PurchaseDetails purchase) {
    if (purchase is! GooglePlayPurchaseDetails ||
        purchase.productID != lifetimeProduct)
      return false;
    final play = purchase.billingClientPurchase;
    return play.packageName == 'com.sugardev.pyramid_cube_solver' &&
        play.products.contains(lifetimeProduct) &&
        play.purchaseState == PurchaseStateWrapper.purchased &&
        play.purchaseToken.isNotEmpty;
  }

  Future<void> syncPlayPurchases() async {
    if (!_android || _closed || _syncingPlay || busy) return;
    _syncingPlay = true;
    // A query started before a fresh purchase must not clear its entitlement.
    final previouslyOwned = owned;
    final revision = _playPurchaseRevision;
    try {
      final play = InAppPurchase.instance
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final response = await play.queryPastPurchases().timeout(
        const Duration(seconds: 8),
      );
      if (response.error != null) return;
      _queue = _queue
          .then((_) async {
            if (_closed || busy) return;
            final purchases = response.pastPurchases.where(_confirmedByPlay);
            if (purchases.isEmpty) {
              if (previouslyOwned &&
                  owned &&
                  revision == _playPurchaseRevision &&
                  await prefs.remove(_key))
                _notify();
              return;
            }
            final purchase = purchases.first;
            if (!owned || purchase.pendingCompletePurchase)
              await _handle(purchase);
          })
          .catchError((Object _) {});
      await _queue;
    } catch (_) {
      // Keep the last known entitlement if Play is unavailable.
    } finally {
      _syncingPlay = false;
    }
  }

  Future<void> _handle(PurchaseDetails purchase) async {
    if (_closed || purchase.productID != lifetimeProduct) return;
    if (_android &&
        purchase is GooglePlayPurchaseDetails &&
        purchase.billingClientPurchase.purchaseState ==
            PurchaseStateWrapper.pending &&
        purchase.status == PurchaseStatus.restored) {
      _end('Payment is pending with Google Play.');
      return;
    }
    switch (purchase.status) {
      case PurchaseStatus.pending:
        notice = 'Payment is pending with the store.';
        _notify();
        return;
      case PurchaseStatus.canceled:
        _end();
        return;
      case PurchaseStatus.error:
        _end('The store could not finish the purchase.');
        return;
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        try {
          if (!await _verify(purchase)) {
            _end('No valid Premium purchase was found.');
            return;
          }
          if (_android) _playPurchaseRevision++;
          if (!await prefs.setBool(_key, true)) {
            throw StateError('Could not save Premium');
          }
          _notify();
          if (purchase.pendingCompletePurchase) {
            await InAppPurchase.instance.completePurchase(purchase);
          }
          _end('Premium unlocked.');
        } catch (_) {
          _end(
            'Could not confirm the purchase. Use Restore purchases to retry.',
          );
        }
    }
  }

  Future<bool> _verify(PurchaseDetails purchase) async {
    if (_android) return _confirmedByPlay(purchase);
    final endpoint = _endpoint;
    final data = purchase.verificationData.serverVerificationData;
    if (endpoint == null || data.isEmpty) return false;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await (() async {
        final request = await client.postUrl(endpoint);
        request.followRedirects = false;
        request.headers.contentType = ContentType.json;
        request.write(
          jsonEncode({
            'store': 'apple',
            'productId': lifetimeProduct,
            'transactionId': purchase.purchaseID,
            'proof': data,
          }),
        );
        final response = await request.close();
        if (response.statusCode != 200)
          throw const HttpException('Verification unavailable');
        final body = await utf8.decoder.bind(response).join();
        return (jsonDecode(body) as Map)['valid'] == true;
      })().timeout(const Duration(seconds: 18));
    } finally {
      client.close(force: true);
    }
  }

  @override
  void dispose() {
    _closed = true;
    _timeout?.cancel();
    _updates?.cancel();
    super.dispose();
  }
}
