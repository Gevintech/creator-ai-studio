import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

import 'api.dart';

/// Credit packs. Create one-time products with exactly these ids in Google Play Console.
class Products {
  static const starter = 'credits_starter_100';
  static const creator = 'credits_creator_300';
  static const pro = 'credits_pro_700';
  static const premium = 'credits_premium_1500';

  static const packs = <String, ({String name, int credits, String price})>{
    starter: (name: 'Starter', credits: 100, price: r'$4.99'),
    creator: (name: 'Creator', credits: 300, price: r'$9.99'),
    pro: (name: 'Pro', credits: 700, price: r'$19.99'),
    premium: (name: 'Premium', credits: 1500, price: r'$38.99'),
  };
}

/// Google Play Billing. Credits are added by the server only after Google confirms the payment.
class PurchaseService {
  PurchaseService({required this.onCredited, required this.onError});

  final void Function(String productId, int balance) onCredited;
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
      final res = await _iap.queryProductDetails(Products.packs.keys.toSet());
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
      onError('This pack is not available yet. Please try again later.');
      return;
    }
    try {
      await _iap.buyConsumable(purchaseParam: PurchaseParam(productDetails: product));
    } catch (_) {
      onError('Could not start the purchase.');
    }
  }

  Future<void> _handle(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
        try {
          final r = await Api.purchase(p.productID, p.verificationData.serverVerificationData);
          onCredited(p.productID, (r['credits'] as num).toInt());
          // Only finish (consume) after the server added the credits.
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        } on ApiError catch (e) {
          onError(e.message);
        }
      } else if (p.status == PurchaseStatus.error) {
        onError(p.error?.message ?? 'Purchase failed.');
        if (p.pendingCompletePurchase) await _iap.completePurchase(p);
      }
    }
  }

  void dispose() => _sub?.cancel();
}
