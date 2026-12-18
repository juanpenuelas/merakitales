import 'dart:async' show unawaited;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'analytics_service.dart';
import 'plan_pricing.dart';
import 'revenuecat_config.dart';

class PurchasesWrapper {
  const PurchasesWrapper();
  Future<void> configure(PurchasesConfiguration configuration) => Purchases.configure(configuration);
  Future<CustomerInfo> getCustomerInfo() => Purchases.getCustomerInfo();
  void addCustomerInfoUpdateListener(void Function(CustomerInfo) listener) =>
      Purchases.addCustomerInfoUpdateListener(listener);
  Future<void> setLogLevel(LogLevel level) => Purchases.setLogLevel(level);
  Future<Offerings> getOfferings() => Purchases.getOfferings();
  Future<CustomerInfo> purchasePackage(Package package) async =>
      (await Purchases.purchase(PurchaseParams.package(package))).customerInfo;
  Future<CustomerInfo> restorePurchases() => Purchases.restorePurchases();
  Future<CustomerInfo> purchaseOption(SubscriptionOption option) async =>
      (await Purchases.purchase(PurchaseParams.subscriptionOption(option))).customerInfo;
  Future<void> presentCodeRedemptionSheet() => Purchases.presentCodeRedemptionSheet();
  Future<Map<String, IntroEligibility>> checkTrialEligibility(List<String> ids) =>
      Purchases.checkTrialOrIntroductoryPriceEligibility(ids);
  Future<CustomerInfo> syncPurchases() async =>
      (await Purchases.syncPurchasesForResult()).customerInfo;
  /// Código de invitación vigente para Android: documento config/codigo_invitacion
  /// con los campos `codigo` y `oferta` (id de la oferta oculta de Google).
  Future<Map<String, dynamic>?> inviteCodeConfig() async =>
      (await FirebaseFirestore.instance.collection('config').doc('codigo_invitacion').get()).data();
}

class PremiumProvider extends ChangeNotifier {
  static bool isPremiumStatic = false;

  bool _isPremium = false;
  bool get isPremium => _isPremium;
  
  CustomerInfo? _customerInfo;
  CustomerInfo? get customerInfo => _customerInfo;

  final PurchasesWrapper _purchases;
  SharedPreferences? _prefs;

  PremiumProvider({
    PurchasesWrapper purchases = const PurchasesWrapper(),
  }) : _purchases = purchases;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _isPremium = _prefs?.getBool('premium_status_cached') ?? false;
    isPremiumStatic = _isPremium;

    if (kIsWeb) {
      debugPrint("RevenueCat is not supported on Web.");
      return;
    }

    try {
      await _purchases.setLogLevel(LogLevel.debug);

      final apiKey = (defaultTargetPlatform == TargetPlatform.android)
          ? RevenueCatConfig.apiKeyAndroid
          : RevenueCatConfig.apiKeyIOS;

      final configuration = PurchasesConfiguration(apiKey)
        ..storeKitVersion = StoreKitVersion.storeKit1;

      await _purchases.configure(configuration);

      _purchases.addCustomerInfoUpdateListener((customerInfo) {
        _updateWithCustomerInfo(customerInfo);
      });

      try {
        final customerInfo = await _purchases.getCustomerInfo();
        await _updateWithCustomerInfo(customerInfo);
      } catch (e) {
        debugPrint("Failed to fetch initial customer info: $e");
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        _lifecycle = AppLifecycleListener(onShow: _syncIfNotPremium);
        unawaited(_syncIfNotPremium());
      }
    } catch (e) {
      debugPrint("RevenueCat failed to initialize: $e");
    }
  }

  AppLifecycleListener? _lifecycle;

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  /// iPhone: un código canjeado fuera de la app (en la App Store) no cuenta
  /// hasta sincronizar. A diferencia de restaurar, no pide la contraseña de Apple.
  Future<void> _syncIfNotPremium() async {
    if (_isPremium) return;
    try {
      await _updateWithCustomerInfo(await _purchases.syncPurchases());
    } catch (e) {
      debugPrint("Purchase sync failed: $e");
    }
  }

  Future<void> _updateWithCustomerInfo(CustomerInfo customerInfo) async {
    _customerInfo = customerInfo;
    final active = customerInfo.entitlements.all[RevenueCatConfig.entitlementId]?.isActive ?? false;
    
    final wasPremium = _isPremium;
    await updatePremiumStatus(active);
    
    // If updatePremiumStatus didn't trigger a notification, trigger one for the customerInfo update
    if (wasPremium == active) {
      notifyListeners();
    }
  }

  Future<void> updatePremiumStatus(bool active) async {
    isPremiumStatic = active;
    if (_isPremium != active) {
      _isPremium = active;
      notifyListeners();
      try {
        final prefs = _prefs ?? await SharedPreferences.getInstance();
        await prefs.setBool('premium_status_cached', active);
      } catch (e) {
        debugPrint("Failed to write premium status to cache: $e");
      }
    }
  }

  Offerings? _offerings;
  Offerings? get offerings => _offerings;
  bool _isLoadingOfferings = false;
  bool get isLoadingOfferings => _isLoadingOfferings;

  // Apple manda la prueba gratis a todos: solo se anuncia a quien es apto.
  Map<String, bool> _iosTrialEligible = {};

  int? trialDaysFor(Package package) => freeTrialDays(package.storeProduct,
      iosEligible: _iosTrialEligible[package.storeProduct.identifier] ?? false);

  Future<void> loadOfferings() async {
    if (kIsWeb) return;
    _isLoadingOfferings = true;
    notifyListeners();
    try {
      _offerings = await _purchases.getOfferings();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ids = [
          for (final p in _offerings?.current?.availablePackages ?? const <Package>[])
            p.storeProduct.identifier
        ];
        final e = await _purchases.checkTrialEligibility(ids);
        _iosTrialEligible = {
          for (final x in e.entries)
            x.key: x.value.status == IntroEligibilityStatus.introEligibilityStatusEligible
        };
      }
    } catch (e) {
      debugPrint("Failed to load RevenueCat offerings: $e");
    } finally {
      _isLoadingOfferings = false;
      notifyListeners();
    }
  }

  Future<bool> purchasePackage(Package package) =>
      _buy(package.packageType.name, () => _purchases.purchasePackage(package));

  /// Compra y apunta en la analítica el intento y su resultado.
  Future<bool> _buy(String plan, Future<CustomerInfo> Function() buy) async {
    if (kIsWeb) return false;
    AnalyticsService.log('purchase_start', {'plan': plan});
    try {
      final customerInfo = await buy();
      await _updateWithCustomerInfo(customerInfo);
      final ok = customerInfo.entitlements.all[RevenueCatConfig.entitlementId]?.isActive ?? false;
      AnalyticsService.log(ok ? 'purchase_ok' : 'purchase_fail', {'plan': plan});
      return ok;
    } catch (e) {
      debugPrint("Purchase failed: $e");
      AnalyticsService.log('purchase_fail', {
        'plan': plan,
        'cancel': e is PlatformException &&
            PurchasesErrorHelper.getErrorCode(e) ==
                PurchasesErrorCode.purchaseCancelledError,
      });
      return false;
    }
  }

  Future<bool> restorePurchases() async {
    if (kIsWeb) return false;
    try {
      final customerInfo = await _purchases.restorePurchases();
      await _updateWithCustomerInfo(customerInfo);
      return customerInfo.entitlements.all[RevenueCatConfig.entitlementId]?.isActive ?? false;
    } catch (e) {
      debugPrint("Restore failed: $e");
      return false;
    }
  }

  Future<void> presentCodeRedemptionSheet() async {
    try {
      await _purchases.presentCodeRedemptionSheet();
    } catch (e) {
      debugPrint("Code redemption sheet failed: $e");
    }
  }

  /// Oferta de Google para el código escrito, o null si no vale.
  Future<SubscriptionOption?> optionForInviteCode(String typed) async {
    final monthly = _offerings?.current?.monthly;
    if (monthly == null) return null;
    try {
      final config = await _purchases.inviteCodeConfig();
      return optionForCode(monthly.storeProduct, typed,
          code: config?['codigo'] as String?, offerId: config?['oferta'] as String?);
    } catch (e) {
      debugPrint("Invite code lookup failed: $e");
      return null;
    }
  }

  Future<bool> purchaseOption(SubscriptionOption option) =>
      _buy('codigo', () => _purchases.purchaseOption(option));
}
