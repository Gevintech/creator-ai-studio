import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

/// Product ids. Create products with exactly these ids in Google Play Console.
class Products {
  static const proMonthly = 'creator_pro_monthly';
  static const proYearly = 'creator_pro_yearly';
  static const credits100 = 'credits_100';
  static const credits500 = 'credits_500';
  static const credits1200 = 'credits_1200';

  static const subscriptions = {proMonthly, proYearly};
  static const creditPacks = {credits100: 100, credits500: 500, credits1200: 1200};
  static const all = {...subscriptions, credits100, credits500, credits1200};
}

typedef PurchaseDelivered = Future<void> Function(String productId);

/// Google Play Billing wrapper.
class PurchaseService {
  PurchaseService(this.onDelivered, this.onError);

  final PurchaseDelivered onDelivered;
  final void Function(String message) onError;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  final Map<String, ProductDetails> products = {};
  bool available = false;

  InAppPurchase get _iap => InAppPurchase.instance;

  Future<void> start() async {
    try {
      available = await _iap.isAvailable();
      if (!available) return;
      _sub = _iap.purchaseStream.listen(_handle, onError: (_) => onError('Purchase failed. Please try again.'));
      final res = await _iap.queryProductDetails(Products.all);
      for (final p in res.productDetails) {
        products[p.id] = p;
      }
    } catch (_) {
      available = false;
    }
  }

  Future<void> buy(String id) async {
    final product = products[id];
    if (!available || product == null) {
      onError('This plan is not available yet. Please try again later.');
      return;
    }
    final param = PurchaseParam(productDetails: product);
    try {
      if (Products.subscriptions.contains(id)) {
        await _iap.buyNonConsumable(purchaseParam: param);
      } else {
        await _iap.buyConsumable(purchaseParam: param);
      }
    } catch (_) {
      onError('Could not start the purchase.');
    }
  }

  Future<void> restore() async {
    if (!available) {
      onError('Google Play is not available on this device.');
      return;
    }
    await _iap.restorePurchases();
  }

  Future<void> _handle(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await onDelivered(p.productID);
        case PurchaseStatus.error:
          onError(p.error?.message ?? 'Purchase failed.');
        case PurchaseStatus.canceled:
        case PurchaseStatus.pending:
          break;
      }
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
  }

  void dispose() => _sub?.cancel();
}
