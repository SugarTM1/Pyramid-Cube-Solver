import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// StoreKit is the source of truth. Completing the tour only skips the tour.
class IosLifetime extends ChangeNotifier {
  static const _channel = MethodChannel('ios/lifetime');
  static const introKey = 'ios_lifetime_intro_seen_v1';

  bool checked = false, owned = false, busy = false, loading = false;
  bool pending = false, _disposed = false;
  String? price, notice;
  int _revision = 0;

  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') await sync();
    });
    await sync();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> sync() async {
    final revision = ++_revision;
    try {
      final access = await _channel
          .invokeMethod<bool>('access')
          .timeout(const Duration(seconds: 8));
      if (_disposed || revision != _revision || access == null) return;
      owned = access;
      if (owned) {
        pending = false;
        notice = null;
      }
    } catch (_) {
      // Preserve current access on a transient channel failure.
    } finally {
      if (!_disposed && revision == _revision) {
        checked = true;
        _notify();
        if (!owned && price == null) unawaited(loadPrice());
      }
    }
  }

  Future<void> loadPrice() async {
    if (_disposed || loading || busy || owned) return;
    loading = true;
    _notify();
    try {
      final value = await _channel
          .invokeMethod<String>('price')
          .timeout(const Duration(seconds: 12));
      price = value != null && value.trim().isNotEmpty ? value : null;
    } catch (_) {
      price = null;
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> checkout({bool restore = false}) async {
    if (_disposed ||
        owned ||
        busy ||
        (!restore && (price == null || pending))) {
      return;
    }
    busy = true;
    notice = null;
    _notify();
    try {
      final status = restore
          ? (await _channel
                        .invokeMethod<bool>('restore')
                        .timeout(const Duration(seconds: 60)) ==
                    true
                ? 'owned'
                : 'missing')
          : await _channel
                .invokeMethod<String>('buy')
                .timeout(const Duration(minutes: 2));
      if (_disposed || owned) return;
      switch (status) {
        case 'owned':
          _revision++;
          owned = true;
          pending = false;
        case 'cancelled':
          break;
        case 'missing':
          pending = false;
          notice = 'No previous purchase found for this Apple Account.';
        case 'pending':
          pending = true;
          notice = 'Waiting for purchase approval.';
        case 'unverified':
          notice = 'Could not verify this purchase. Try Restore purchases.';
        default:
          notice = 'Purchases are unavailable. Check your App Store settings.';
      }
    } catch (_) {
      notice = 'Could not reach the App Store. Try Restore purchases.';
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _channel.setMethodCallHandler(null);
    super.dispose();
  }
}

class LifetimeOffer extends StatelessWidget {
  const LifetimeOffer({super.key, required this.store});
  final IosLifetime store;

  Future<void> _privacy(BuildContext context) async {
    try {
      if (await const MethodChannel(
            'pyramid/ios_support',
          ).invokeMethod<bool>('openPrivacyPolicy') ==
          true) {
        return;
      }
    } on PlatformException {
      // Keep support reachable even when opening Safari is restricted.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contact sugardevteam@gmail.com for help.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final price = store.price;
      final waiting = store.busy || store.loading;
      const light = Color(0xffc2d1ee);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Solve your Pyraminx step by step, practice in 3D and follow six guided lessons.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'One purchase required for full access. No subscription.',
            textAlign: TextAlign.center,
            style: TextStyle(color: light, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: waiting || store.pending
                ? null
                : price == null
                ? store.sync
                : () => store.checkout(),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xffffda82),
              foregroundColor: const Color(0xff080f25),
              disabledBackgroundColor: const Color(0xff293a56),
              disabledForegroundColor: light,
              minimumSize: const Size(0, 56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Text(
              store.busy
                  ? 'Waiting for the App Store…'
                  : store.pending
                  ? 'Purchase pending'
                  : store.loading
                  ? 'Checking price…'
                  : price == null
                  ? 'Try again'
                  : 'Unlock forever · $price',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ),
          if (store.notice != null || (price == null && !waiting))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  store.notice ??
                      'App Store price unavailable. Check your connection.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: light),
                ),
              ),
            ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: store.busy ? null : () => store.checkout(restore: true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              disabledForegroundColor: light,
            ),
            child: const Text('Restore purchases'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: light),
            onPressed: () => _privacy(context),
            child: const Text('Privacy policy'),
          ),
        ],
      );
    },
  );
}
