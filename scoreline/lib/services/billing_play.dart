import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'billing.dart';

/// Google Play Billing for ScoreMate Premium. Ad removal is the only benefit, so the
/// subscription is checked on the phone (Google Play keeps the record per account);
/// purchases are acknowledged straight away so Google never auto-refunds them.
class PlayBilling implements Billing {
  final _events = StreamController<BillingEvent>.broadcast();
  StreamSubscription<List<PurchaseDetails>>? _sub;
  bool _available = false;

  InAppPurchase get _iap => InAppPurchase.instance;

  @override
  Stream<BillingEvent> get events => _events.stream;

  @override
  Future<bool> init() async {
    try {
      _available = await _iap.isAvailable();
      if (_available) _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (_) => _events.add(BillingEvent.error));
    } catch (_) {
      _available = false;
    }
    return _available;
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.productID != Premium.productId) continue;
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (p.pendingCompletePurchase) {
            try {
              await _iap.completePurchase(p);
            } catch (_) {}
          }
          _events.add(BillingEvent.purchased);
        case PurchaseStatus.pending:
          _events.add(BillingEvent.pending);
        case PurchaseStatus.canceled:
          _events.add(BillingEvent.canceled);
        case PurchaseStatus.error:
          _events.add(BillingEvent.error);
      }
    }
  }

  @override
  Future<bool?> hasActive() async {
    if (!_available) return null;
    try {
      final addition = _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final r = await addition.queryPastPurchases();
      if (r.error != null) return null;
      var active = false;
      for (final p in r.pastPurchases) {
        if (p.productID != Premium.productId || p.status != PurchaseStatus.purchased) continue;
        active = true;
        if (p.pendingCompletePurchase) {
          try {
            await _iap.completePurchase(p);
          } catch (_) {}
        }
      }
      return active;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<PremiumPlan>> plans() async {
    if (!_available) return const [];
    try {
      final r = await _iap.queryProductDetails({Premium.productId});
      final byPlan = <String, PremiumPlan>{};
      for (final d in r.productDetails.whereType<GooglePlayProductDetails>()) {
        final i = d.subscriptionIndex;
        final offers = d.productDetails.subscriptionOfferDetails;
        if (i == null || offers == null || i >= offers.length) continue;
        final offer = offers[i];
        if (offer.basePlanId != Premium.monthly && offer.basePlanId != Premium.yearly) continue;
        if (offer.pricingPhases.isEmpty) continue;
        final last = offer.pricingPhases.last;
        final first = offer.pricingPhases.first;
        final trial = offer.pricingPhases.length > 1 && first.priceAmountMicros == 0 ? _days(first.billingPeriod) : 0;
        final plan = PremiumPlan(
          basePlan: offer.basePlanId,
          price: last.formattedPrice,
          priceMicros: last.priceAmountMicros,
          currency: last.priceCurrencyCode,
          trialDays: trial,
          perMonth: offer.basePlanId == Premium.yearly ? _money(last.priceCurrencyCode, last.priceAmountMicros / 12) : null,
          raw: d,
        );
        // Google lists the base plan and each offer the user may take; prefer the trial.
        final had = byPlan[offer.basePlanId];
        if (had == null || plan.trialDays > had.trialDays) byPlan[offer.basePlanId] = plan;
      }
      return [
        if (byPlan[Premium.yearly] != null) byPlan[Premium.yearly]!,
        if (byPlan[Premium.monthly] != null) byPlan[Premium.monthly]!,
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> buy(PremiumPlan plan) async {
    final d = plan.raw;
    if (d is! ProductDetails) {
      _events.add(BillingEvent.error);
      return;
    }
    try {
      await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: d));
    } catch (_) {
      _events.add(BillingEvent.error);
    }
  }
}

/// "P1W" → 7, "P3D" → 3, "P1M" → 30.
int _days(String iso) {
  final m = RegExp(r'^P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?$').firstMatch(iso);
  if (m == null) return 0;
  int g(int i) => int.tryParse(m[i] ?? '') ?? 0;
  return g(1) * 365 + g(2) * 30 + g(3) * 7 + g(4);
}

String _money(String currency, double micros) {
  final v = micros / 1e6;
  final s = v >= 100 ? v.round().toString() : v.toStringAsFixed(2);
  return '$currency $s';
}
