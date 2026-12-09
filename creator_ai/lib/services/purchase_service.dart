import 'dart:async';

import 'package:flutter/foundation.dart';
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

  /// Subscriptions. Create these subscription ids (with a base plan each) in Google Play Console.
  static const weekly = 'pro_weekly';
  static const yearly = 'pro_yearly';

  static const plans = <String, ({String name, int credits, String every, String price})>{
    weekly: (name: 'Pro Weekly', credits: 150, every: 'week', price: r'$6.99'),
    yearly: (name: 'Pro Yearly', credits: 200, every: 'month', price: r'$49.99'),
  };

  static bool isPlan(String id) => plans.containsKey(id);
}

/// Where a credit-pack purchase is in its life.
enum PurchasePhase { idle, buying, pending, verifying, confirmed, failed, canceled }

class PurchaseStatusInfo {
  const PurchaseStatusInfo(this.phase, {this.productId, this.message, this.balance, this.canRetry = false});
  final PurchasePhase phase;
  final String? productId;
  final String? message;
  final int? balance;

  /// True when retrying will re-check a payment Google already took (no second charge).
  final bool canRetry;

  static const idle = PurchaseStatusInfo(PurchasePhase.idle);
}

/// Google Play Billing. Credits are added by the server only after Google confirms the payment.
/// Unconfirmed payments stay unconsumed in Google Play, so they are found again and retried.
class PurchaseService {
  PurchaseService({required this.onCredited, required this.onError, this.onSubscription});

  final void Function(String productId, int balance) onCredited;

  /// Verifies a subscription with the server. Returns null when active, or a message.
  final Future<String?> Function(String productId, String token)? onSubscription;
  final void Function(String message) onError;
  final ValueNotifier<PurchaseStatusInfo> status = ValueNotifier(PurchaseStatusInfo.idle);
  StreamSubscription<List<PurchaseDetails>>? _sub;
  final Map<String, ProductDetails> products = {};
  PurchaseDetails? _unconfirmed;
  bool available = false;

  InAppPurchase get _iap => InAppPurchase.instance;

  Future<void> start() async {
    try {
      available = await _iap.isAvailable();
      if (!available) return;
      _sub = _iap.purchaseStream.listen(_handle, onError: (_) {
        _set(const PurchaseStatusInfo(PurchasePhase.failed, message: 'Google Play could not finish the payment. Please try again.'));
      });
      final res = await _iap.queryProductDetails({...Products.packs.keys, ...Products.plans.keys});
      for (final p in res.productDetails) {
        // Subscriptions list one entry per offer; keep the first (base plan or intro offer).
        products.putIfAbsent(p.id, () => p);
      }
      // Re-delivers any paid pack whose credits were never confirmed.
      await _iap.restorePurchases();
    } catch (_) {
      available = false;
    }
  }

  void _set(PurchaseStatusInfo s) {
    status.value = s;
    if (s.phase == PurchasePhase.failed && s.message != null) onError(s.message!);
  }

  Future<void> buy(String id) async {
    final phase = status.value.phase;
    if (phase == PurchasePhase.buying || phase == PurchasePhase.verifying) return;
    final product = products[id];
    if (!available || product == null) {
      _set(PurchaseStatusInfo(PurchasePhase.failed, productId: id, message: 'This pack is not available yet. Please try again later.'));
      return;
    }
    _set(PurchaseStatusInfo(PurchasePhase.buying, productId: id));
    try {
      if (Products.isPlan(id)) {
        await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));
      } else {
        await _iap.buyConsumable(purchaseParam: PurchaseParam(productDetails: product));
      }
    } catch (_) {
      _set(PurchaseStatusInfo(PurchasePhase.failed, productId: id, message: 'Could not open Google Play. Please try again.'));
    }
  }

  /// Retries the last purchase: re-checks a paid one, or reopens Google Play otherwise.
  Future<void> retry() async {
    final s = status.value;
    if (_unconfirmed != null) return _verify(_unconfirmed!);
    if (s.phase == PurchasePhase.pending) {
      await _iap.restorePurchases();
      return;
    }
    if (s.productId != null) await buy(s.productId!);
  }

  void dismiss() => status.value = PurchaseStatusInfo.idle;

  Future<void> _verify(PurchaseDetails p) async {
    _set(PurchaseStatusInfo(PurchasePhase.verifying, productId: p.productID));
    if (Products.isPlan(p.productID)) {
      final err = await onSubscription?.call(p.productID, p.verificationData.serverVerificationData);
      if (err == null) {
        // Acknowledge only after the server confirmed it (unacknowledged plans are refunded by Google).
        if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        _unconfirmed = null;
        _set(PurchaseStatusInfo(PurchasePhase.confirmed, productId: p.productID));
      } else if (p.status == PurchaseStatus.restored) {
        // An expired plan found while restoring: nothing to do.
        _set(PurchaseStatusInfo.idle);
      } else {
        _unconfirmed = p;
        _set(PurchaseStatusInfo(PurchasePhase.failed,
            productId: p.productID, canRetry: true, message: '$err Your payment is safe - tap Retry.'));
      }
      return;
    }
    try {
      final r = await Api.purchase(p.productID, p.verificationData.serverVerificationData);
      final balance = (r['credits'] as num).toInt();
      // Only finish (consume) after the server added the credits.
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
      _unconfirmed = null;
      _set(PurchaseStatusInfo(PurchasePhase.confirmed, productId: p.productID, balance: balance));
      onCredited(p.productID, balance);
    } on ApiError catch (e) {
      _unconfirmed = p;
      _set(PurchaseStatusInfo(PurchasePhase.failed,
          productId: p.productID,
          canRetry: true,
          message: '${e.message} Your payment is safe - tap Retry to confirm your credits.'));
    }
  }

  Future<void> _handle(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _verify(p);
        case PurchaseStatus.pending:
          _set(PurchaseStatusInfo(PurchasePhase.pending,
              productId: p.productID,
              message: 'Waiting for Google Play to approve your payment. Credits are added as soon as it clears.'));
        case PurchaseStatus.error:
          _set(PurchaseStatusInfo(PurchasePhase.failed,
              productId: p.productID, message: p.error?.message ?? 'The payment did not go through. You were not charged.'));
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        case PurchaseStatus.canceled:
          _set(PurchaseStatusInfo(PurchasePhase.canceled, productId: p.productID, message: 'Purchase canceled. You were not charged.'));
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
      }
    }
  }

  void dispose() {
    _sub?.cancel();
    status.dispose();
  }
}
