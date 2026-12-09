import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AndroidAds {
  static const _channel = MethodChannel('pyramid/interstitials');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool privacyRequired = false;
  bool _premium = true;

  bool get canOfferAd => supported && !_premium;

  Future<bool> _call(String method, [Map<String, Object>? arguments]) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> start({required bool premium}) async {
    _premium = premium;
    privacyRequired = await _call('start', {'premium': premium});
  }

  void updatePremium(bool premium) {
    if (premium == _premium) return;
    _premium = premium;
    _call('setPremium', {'premium': premium});
  }

  Future<bool> onboarding() async => canOfferAd && await _call('onboarding');

  Future<bool> daily() async => canOfferAd && await _call('daily');

  Future<bool> privacy() async =>
      canOfferAd && privacyRequired && await _call('privacy');
}
