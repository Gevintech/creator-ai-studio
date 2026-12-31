import 'dart:async';

/// ScoreMate Premium: one Google Play subscription that removes all ads.
/// Base plans `monthly` and `yearly`; the yearly plan has a 1-week free trial
/// (offer `freetrial`, new subscribers only). Created by play-store/publish.py.
class Premium {
  static const productId = 'scoremate_premium';
  static const monthly = 'monthly';
  static const yearly = 'yearly';
  static const trialOffer = 'freetrial';
  static const manageUrl = 'https://play.google.com/store/account/subscriptions?sku=$productId&package=com.creatorai.pro';
}

/// A plan as Google Play prices it for this user.
class PremiumPlan {
  const PremiumPlan({
    required this.basePlan,
    required this.price,
    this.perMonth,
    this.trialDays = 0,
    this.priceMicros = 0,
    this.currency = '',
    this.raw,
  });

  /// [Premium.monthly] or [Premium.yearly].
  final String basePlan;

  /// Recurring price, already formatted by Google Play (e.g. "UGX 37,000").
  final String price;

  /// For the yearly plan: what it costs per month, for comparison.
  final String? perMonth;

  /// Free trial length; 0 when this user can't get a trial.
  final int trialDays;
  final int priceMicros;
  final String currency;

  /// The store's own product object, passed back to [Billing.buy].
  final Object? raw;

  bool get isYearly => basePlan == Premium.yearly;
}

enum BillingEvent { purchased, pending, canceled, error }

abstract class Billing {
  /// False when Google Play billing isn't available (no Play Store, emulator, tests).
  Future<bool> init();

  /// Whether this Google account has an active Premium subscription. Null when it
  /// couldn't be checked (offline): keep what was known before.
  Future<bool?> hasActive();

  /// Plans with local prices, yearly first. Empty when the store can't be reached.
  Future<List<PremiumPlan>> plans();

  /// Opens Google Play's purchase sheet. The result arrives on [events].
  Future<void> buy(PremiumPlan plan);

  Stream<BillingEvent> get events;
}

/// No store (tests and non-Android). [active] and [available] can be set by tests.
class NoBilling implements Billing {
  NoBilling({this.available = false, this.active = false, List<PremiumPlan>? plans}) : _plans = plans ?? const [];
  bool available;
  bool active;
  final List<PremiumPlan> _plans;
  final _events = StreamController<BillingEvent>.broadcast();
  final bought = <String>[];

  @override
  Future<bool> init() async => available;
  @override
  Future<bool?> hasActive() async => available ? active : false;
  @override
  Future<List<PremiumPlan>> plans() async => available ? _plans : const [];
  @override
  Future<void> buy(PremiumPlan plan) async {
    bought.add(plan.basePlan);
    active = true;
    _events.add(BillingEvent.purchased);
  }

  @override
  Stream<BillingEvent> get events => _events.stream;
}
