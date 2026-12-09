import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:merakitales/backend/backend.dart';
import 'package:merakitales/components/parental_gate.dart';
import 'package:merakitales/components/subscription_legal_links.dart';
import 'package:merakitales/services/analytics_service.dart';
import 'package:merakitales/services/plan_pricing.dart';
import 'package:merakitales/services/subscription_service.dart';

class PaywallWidget extends StatefulWidget {
  const PaywallWidget({super.key, this.source = ''});

  /// Desde dónde se abre, para la analítica.
  final String source;

  static String routeName = 'Paywall';
  static String routePath = '/paywall';

  @override
  State<PaywallWidget> createState() => _PaywallWidgetState();
}

class _PaywallWidgetState extends State<PaywallWidget> {
  bool _isProcessingGatedAction = false;
  // El anual es el plan marcado por defecto; true si el usuario elige el mensual.
  bool _chooseMonthly = false;
  // Portadas y número de cuentos con vídeo, para enseñar lo que se compra.
  Future<_Catalog>? _catalog;

  @override
  void initState() {
    super.initState();
    AnalyticsService.log('paywall_view', {'src': widget.source});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<PremiumProvider>(context, listen: false);
      if (provider.offerings == null && !provider.isLoadingOfferings) {
        provider.loadOfferings();
      }
    });
  }

  Future<void> _handlePurchase(
          BuildContext context, PremiumProvider provider, Package package) =>
      _gated(context,
          () => _runPurchase(context, () => provider.purchasePackage(package)));

  /// Pregunta para adultos y, si se acierta, [action]. Evita dobles toques.
  Future<void> _gated(
      BuildContext context, Future<void> Function() action) async {
    if (_isProcessingGatedAction) return;
    _isProcessingGatedAction = true;
    try {
      final verified = await ParentalGate.verify(context);
      if (!verified || !context.mounted) return;
      await action();
    } finally {
      _isProcessingGatedAction = false;
    }
  }

  /// iPhone: la ventana de Apple para canjear códigos. Android: la app pide el
  /// código y, si vale, compra la oferta oculta de Google que le corresponde.
  Future<void> _handleCode(BuildContext context, PremiumProvider provider) =>
      _gated(context, () async {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          await provider.presentCodeRedemptionSheet();
          return;
        }
        final isSpanish = Localizations.localeOf(context).languageCode == 'es';
        final typed = await _askCode(context, isSpanish);
        if (typed == null || typed.trim().isEmpty || !context.mounted) return;
        final option = await provider.optionForInviteCode(typed);
        if (!context.mounted) return;
        if (option == null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
              isSpanish
                  ? 'Este código no es válido.'
                  : 'This code is not valid.',
              style: GoogleFonts.readexPro(),
            ),
            backgroundColor: Colors.orange,
          ));
          return;
        }
        await _runPurchase(context, () => provider.purchaseOption(option));
      });

  Future<String?> _askCode(BuildContext context, bool isSpanish) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isSpanish ? 'Código de invitación' : 'Invitation code'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
              hintText: isSpanish ? 'Escribe tu código' : 'Enter your code'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(isSpanish ? 'Cancelar' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(isSpanish ? 'Usar código' : 'Use code'),
          ),
        ],
      ),
    );
  }

  Future<void> _runPurchase(
      BuildContext context, Future<bool> Function() buy) async {
    // Show a loading overlay
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(_amber),
          ),
        ),
      ),
    );

    final success = await buy();

    if (!context.mounted) return;
    Navigator.of(context).pop(); // Dismiss loading overlay

    final languageCode = Localizations.localeOf(context).languageCode;
    final isSpanish = languageCode == 'es';

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSpanish
                ? '¡Gracias por hacerte Premium!'
                : 'Thank you for upgrading to Premium!',
            style: GoogleFonts.readexPro(),
          ),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.of(context).pop(); // Pop paywall screen
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSpanish
                ? 'La compra no se pudo completar.'
                : 'The purchase could not be completed.',
            style: GoogleFonts.readexPro(),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _handleRestore(
      BuildContext context, PremiumProvider provider) async {
    if (_isProcessingGatedAction) return;
    _isProcessingGatedAction = true;
    try {
      final verified = await ParentalGate.verify(context);
      if (!verified) return;

      if (!context.mounted) return;

      // Show a loading overlay
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const PopScope(
          canPop: false,
          child: Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(_amber),
            ),
          ),
        ),
      );

      final success = await provider.restorePurchases();

      if (!context.mounted) return;
      Navigator.of(context).pop(); // Dismiss loading overlay

      final languageCode = Localizations.localeOf(context).languageCode;
      final isSpanish = languageCode == 'es';

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isSpanish
                  ? '¡Compras restauradas con éxito!'
                  : 'Purchases restored successfully!',
              style: GoogleFonts.readexPro(),
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop(); // Pop paywall screen
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isSpanish
                  ? 'No se encontraron compras premium anteriores.'
                  : 'No previous premium purchases found.',
              style: GoogleFonts.readexPro(),
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } finally {
      _isProcessingGatedAction = false;
    }
  }

  /// Tres portadas de cuentos premium y cuántos cuentos tienen voz y vídeo.
  static Future<_Catalog> _loadCatalog(String lang) async {
    final snap =
        await TalesRecord.collection.where('lang', isEqualTo: lang).get();
    final tales = snap.docs.map(TalesRecord.fromSnapshot).toList()
      ..sort((a, b) => b.taleId.compareTo(a.taleId));
    final covers = tales
        .where((t) => t.isPremiumTale && t.imageUrl640px.isNotEmpty)
        .map((t) => t.imageUrl640px)
        .take(3)
        .toList();
    final withVideo = tales.where((t) => t.videoUrl.isNotEmpty).length;
    return _Catalog(covers: covers, withVideo: withVideo);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<PremiumProvider>(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final isSpanish = languageCode == 'es';
    _catalog ??= _loadCatalog(languageCode);

    Package? monthlyPackage;
    Package? annualPackage;
    if (provider.offerings != null && provider.offerings!.current != null) {
      monthlyPackage = provider.offerings!.current!.monthly;
      annualPackage = provider.offerings!.current!.annual;
    }
    // Plan marcado: el anual salvo que se haya elegido el mensual (o no exista).
    final selectedPackage = _chooseMonthly
        ? (monthlyPackage ?? annualPackage)
        : (annualPackage ?? monthlyPackage);

    return Scaffold(
      backgroundColor: _night,
      // Sin AppBar nadie pide el color de los iconos: el fondo es siempre oscuro.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    color: _surface,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: isSpanish ? 'Cerrar' : 'Close',
                      icon: const Icon(Icons.close, color: _cream),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: FutureBuilder<_Catalog>(
                        future: _catalog,
                        builder: (context, snap) {
                          final catalog = snap.data;
                          return Column(
                            children: [
                              _CoverFan(covers: catalog?.covers ?? const []),
                              const SizedBox(height: 18),
                              ..._header(catalog, isSpanish),
                              const SizedBox(height: 20),
                              ..._benefits(isSpanish),
                              const SizedBox(height: 30),
                              _buildPurchaseCard(
                                context: context,
                                provider: provider,
                                monthlyPackage: monthlyPackage,
                                annualPackage: annualPackage,
                                selectedPackage: selectedPackage,
                                isSpanish: isSpanish,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _header(_Catalog? catalog, bool isSpanish) {
    final n = catalog?.withVideo ?? 0;
    final subtitle = isSpanish
        ? (n > 0
            ? '$n cuentos con voz narrada e ilustraciones que se mueven despacio.'
            : 'Cuentos originales con voz narrada e ilustraciones que se mueven despacio.')
        : (n > 0
            ? '$n tales with a narrated voice and gently moving illustrations.'
            : 'Original tales with a narrated voice and gently moving illustrations.');
    return [
      Text(
        isSpanish
            ? 'Todos los cuentos, todas las noches'
            : 'Every tale, every night',
        textAlign: TextAlign.center,
        style: GoogleFonts.fraunces(
          color: _cream,
          fontSize: 28,
          height: 1.15,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        subtitle,
        textAlign: TextAlign.center,
        style: GoogleFonts.nunito(color: _soft, fontSize: 15, height: 1.5),
      ),
    ];
  }

  // Solo lo que la app hace de verdad: nada de "sin anuncios" (la app entera
  // ya no tiene publicidad) ni "modo offline" (nunca existio).
  List<Widget> _benefits(bool isSpanish) {
    final items = [
      (
        Icons.menu_book_outlined,
        isSpanish ? 'Sin límite semanal' : 'No weekly limit',
        isSpanish
            ? 'Abre todos los que quieras, cada noche.'
            : 'Open as many as you like, every night.',
      ),
      (
        Icons.auto_awesome_outlined,
        isSpanish ? 'Un cuento nuevo cada jueves' : 'A new tale every Thursday',
        isSpanish
            ? 'La colección sigue creciendo.'
            : 'The collection keeps growing.',
      ),
      (
        Icons.bedtime_outlined,
        isSpanish
            ? 'Cuentos seguidos hasta que se duerma'
            : 'Tales back to back until they fall asleep',
        isSpanish
            ? 'Elige 30 minutos, 1 hora o 2 horas.'
            : 'Choose 30 minutes, 1 hour or 2 hours.',
      ),
    ];
    return [
      for (final (icon, title, desc) in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _amber.withValues(alpha: 0.12),
                ),
                child: Icon(icon, color: _amber, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.nunito(
                        color: _cream,
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      desc,
                      style: GoogleFonts.nunito(
                          color: _muted, fontSize: 14, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _buildPurchaseCard({
    required BuildContext context,
    required PremiumProvider provider,
    required Package? monthlyPackage,
    required Package? annualPackage,
    required Package? selectedPackage,
    required bool isSpanish,
  }) {
    final store = defaultTargetPlatform == TargetPlatform.android
        ? 'Google Play'
        : 'Apple';
    if (provider.isPremium) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: _surface,
          border: Border.all(color: _amber, width: 2),
        ),
        child: Column(
          children: [
            const Icon(Icons.check_circle_outline, color: _amber, size: 44),
            const SizedBox(height: 12),
            Text(
              isSpanish
                  ? '¡Ya eres miembro Premium!'
                  : 'You are already a Premium member!',
              textAlign: TextAlign.center,
              style: GoogleFonts.fraunces(
                  color: _cream, fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              isSpanish
                  ? 'Disfruta de todos los cuentos en este dispositivo.'
                  : 'Enjoy every tale on this device.',
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(color: _soft, fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (provider.isLoadingOfferings) {
      return const SizedBox(
        height: 200,
        child: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(_amber),
          ),
        ),
      );
    }

    final isPreviewOnly = kIsWeb || selectedPackage == null;
    final isAnnual =
        selectedPackage != null && selectedPackage == annualPackage;
    final trialDays =
        selectedPackage == null ? null : provider.trialDaysFor(selectedPackage);
    final price = selectedPackage?.storeProduct.priceString ?? '';
    final planPrice = isSpanish
        ? '$price al ${isAnnual ? 'año' : 'mes'}'
        : '$price a ${isAnnual ? 'year' : 'month'}';
    // Guideline 3.1.2: si hay prueba, decir cuánto dura y qué se cobra después.
    final trialLegal = trialDays == null
        ? ''
        : isSpanish
            ? 'Incluye una prueba gratuita de $trialDays días: si no la cancelas antes de que termine, se cobrará $planPrice. '
            : 'Includes a $trialDays-day free trial: unless you cancel before it ends, you will be charged $planPrice. ';
    final ctaText = trialDays != null
        ? (isSpanish
            ? 'Empezar $trialDays días gratis'
            : 'Try $trialDays days free')
        : (isSpanish ? 'Hazte Premium' : 'Go Premium');
    final priceLine = selectedPackage == null
        ? null
        : trialDays != null
            ? (isSpanish
                ? 'Gratis $trialDays días. Después, $planPrice. Cancela cuando quieras.'
                : 'Free for $trialDays days, then $planPrice. Cancel anytime.')
            : (isSpanish
                ? '$planPrice. Cancela cuando quieras.'
                : '$planPrice. Cancel anytime.');
    final annualCard = annualPackage == null
        ? null
        : _buildPlanCard(
            selected: isAnnual,
            onTap: () => setState(() => _chooseMonthly = false),
            title: isSpanish ? 'Anual' : 'Yearly',
            price: annualPackage.storeProduct.priceString,
            unit: isSpanish ? 'al año' : 'a year',
            detail: annualPackage.storeProduct.pricePerMonthString == null
                ? null
                : (isSpanish
                    ? 'Sale a ${annualPackage.storeProduct.pricePerMonthString} al mes'
                    : 'Just ${annualPackage.storeProduct.pricePerMonthString} a month'),
            badge: _savingsBadge(monthlyPackage, annualPackage, isSpanish),
          );
    final monthlyCard = monthlyPackage == null
        ? null
        : _buildPlanCard(
            selected: !isAnnual,
            onTap: () => setState(() => _chooseMonthly = true),
            title: isSpanish ? 'Mensual' : 'Monthly',
            price: monthlyPackage.storeProduct.priceString,
            unit: isSpanish ? 'al mes' : 'a month',
          );

    return Column(
      children: [
        if (annualCard != null || monthlyCard != null)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (annualCard != null) Expanded(child: annualCard),
                if (annualCard != null && monthlyCard != null)
                  const SizedBox(width: 12),
                if (monthlyCard != null) Expanded(child: monthlyCard),
              ],
            ),
          ),
        const SizedBox(height: 20),
        if (isPreviewOnly)
          Padding(
            padding: const EdgeInsets.only(bottom: 16.0),
            child: Text(
              kIsWeb
                  ? (isSpanish
                      ? 'Nota: Las compras en la aplicación no están soportadas en Web. Mostrando vista previa.'
                      : 'Note: In-app purchases are not supported on Web. Showing preview.')
                  : (isSpanish
                      ? 'No se pudieron cargar los precios actualizados. Por favor, comprueba tu conexión.'
                      : 'Failed to load live store prices. Please check your connection.'),
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(color: _amber, fontSize: 13),
            ),
          ),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            onPressed: isPreviewOnly
                ? null
                : () => _handlePurchase(context, provider, selectedPackage),
            style: FilledButton.styleFrom(
              backgroundColor: _amber,
              foregroundColor: _ink,
              disabledBackgroundColor: _surface,
              disabledForegroundColor: _muted,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              textStyle:
                  GoogleFonts.nunito(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            child: Text(ctaText),
          ),
        ),
        if (priceLine != null) ...[
          const SizedBox(height: 10),
          Text(
            priceLine,
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(color: _soft, fontSize: 13, height: 1.45),
          ),
        ],
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton(
              onPressed:
                  isPreviewOnly ? null : () => _handleCode(context, provider),
              child: Text(
                isSpanish ? '¿Tienes un código?' : 'Have a code?',
                style: GoogleFonts.nunito(
                  color: isPreviewOnly ? _muted : _amber,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            TextButton(
              onPressed: isPreviewOnly
                  ? null
                  : () => _handleRestore(context, provider),
              child: Text(
                isSpanish ? 'Restaurar compras' : 'Restore purchases',
                style: GoogleFonts.nunito(
                  color: isPreviewOnly ? _muted : _cream,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Guideline 3.1.2(c): duracion, renovacion y enlaces legales tienen
        // que estar en el propio flujo de compra, no solo en la ficha.
        Text(
          trialLegal +
              (isAnnual
                  ? (isSpanish
                      ? 'Suscripción anual de renovación automática. El pago se carga a tu cuenta de $store al confirmar la compra y se renueva cada año al mismo precio salvo que la canceles al menos 24 horas antes de que termine el periodo en curso. Puedes gestionarla o cancelarla en los ajustes de tu cuenta.'
                      : 'Auto-renewing yearly subscription. Payment is charged to your $store account at confirmation of purchase and renews every year at the same price unless you cancel at least 24 hours before the end of the current period. You can manage or cancel it in your account settings.')
                  : isSpanish
                      ? 'Suscripción mensual de renovación automática. El pago se carga a tu cuenta de $store al confirmar la compra y se renueva cada mes al mismo precio salvo que la canceles al menos 24 horas antes de que termine el periodo en curso. Puedes gestionarla o cancelarla en los ajustes de tu cuenta.'
                      : 'Auto-renewing monthly subscription. Payment is charged to your $store account at confirmation of purchase and renews every month at the same price unless you cancel at least 24 hours before the end of the current period. You can manage or cancel it in your account settings.'),
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(color: _legal, fontSize: 11, height: 1.5),
        ),
        const SizedBox(height: 12),
        SubscriptionLegalLinks(isSpanish: isSpanish, color: _soft),
      ],
    );
  }

  String? _savingsBadge(Package? monthly, Package annual, bool isSpanish) {
    if (monthly == null) return null;
    final n = annualSavingsPercent(
      monthlyPrice: monthly.storeProduct.price,
      annualPrice: annual.storeProduct.price,
    );
    if (n == null) return null;
    return isSpanish ? 'AHORRA $n %' : 'SAVE $n%';
  }

  Widget _buildPlanCard({
    required bool selected,
    required VoidCallback onTap,
    required String title,
    required String price,
    required String unit,
    String? detail,
    String? badge,
  }) {
    return Semantics(
      selected: selected,
      button: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: selected ? _amber.withValues(alpha: 0.10) : _surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: selected ? _amber : _border, width: 2),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 104),
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.nunito(
                          color: _soft,
                          fontSize: 14,
                          fontWeight: FontWeight.w700),
                    ),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: '$price ',
                          style: GoogleFonts.fraunces(
                              color: _cream,
                              fontSize: 24,
                              height: 1.2,
                              fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          text: unit,
                          style: GoogleFonts.nunito(
                              color: _muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                      ]),
                    ),
                    if (detail != null)
                      Text(
                        detail,
                        style: GoogleFonts.nunito(
                            color: _amber,
                            fontSize: 13,
                            fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              top: -11,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _amber,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: GoogleFonts.nunito(
                    color: _ink,
                    fontSize: 11,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Colores de la marca en modo noche (los mismos que el tema oscuro de la app).
const _night = Color(0xFF121814);
const _surface = Color(0xFF1C2620);
const _border = Color(0xFF2E3B33);
const _cream = Color(0xFFF3EDE0);
const _soft = Color(0xFFC9D3CA);
const _muted = Color(0xFFAAB8AC);
const _legal = Color(0xFF8E9A90);
const _amber = Color(0xFFE8A33D);
const _ink = Color(0xFF1A1408);

class _Catalog {
  const _Catalog({required this.covers, required this.withVideo});
  final List<String> covers;
  final int withVideo;
}

/// Tres portadas en abanico; mientras cargan se ven sus huecos.
class _CoverFan extends StatelessWidget {
  const _CoverFan({required this.covers});
  final List<String> covers;

  Widget _cover(int i, double w, double h, double r) {
    final url = i < covers.length ? covers[i] : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: SizedBox(
        width: w,
        height: h,
        child: url == null
            ? const ColoredBox(color: _surface)
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) => const ColoredBox(color: _surface),
                errorWidget: (_, __, ___) => const ColoredBox(color: _surface),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // En móviles estrechos el abanico se encoge entero en vez de descolocarse.
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          height: 136,
          width: 330,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 18,
                child: Transform.rotate(
                  angle: -0.12,
                  child: Opacity(opacity: 0.85, child: _cover(1, 150, 112, 14)),
                ),
              ),
              Positioned(
                right: 0,
                top: 18,
                child: Transform.rotate(
                  angle: 0.12,
                  child: Opacity(opacity: 0.85, child: _cover(2, 150, 112, 14)),
                ),
              ),
              Positioned(
                left: 77,
                top: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x80000000),
                          blurRadius: 30,
                          offset: Offset(0, 12)),
                    ],
                  ),
                  child: _cover(0, 176, 132, 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
