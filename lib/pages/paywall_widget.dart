import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:merakitales/components/parental_gate.dart';
import 'package:merakitales/components/subscription_legal_links.dart';
import 'package:merakitales/services/plan_pricing.dart';
import 'package:merakitales/services/subscription_service.dart';

class PaywallWidget extends StatefulWidget {
  const PaywallWidget({super.key});

  static String routeName = 'Paywall';
  static String routePath = '/paywall';

  @override
  State<PaywallWidget> createState() => _PaywallWidgetState();
}

class _PaywallWidgetState extends State<PaywallWidget> {
  bool _isProcessingGatedAction = false;
  // El anual es el plan marcado por defecto; true si el usuario elige el mensual.
  bool _chooseMonthly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<PremiumProvider>(context, listen: false);
      if (provider.offerings == null && !provider.isLoadingOfferings) {
        provider.loadOfferings();
      }
    });
  }

  Future<void> _handlePurchase(BuildContext context, PremiumProvider provider, Package package) =>
      _gated(context, () => _runPurchase(context, () => provider.purchasePackage(package)));

  /// Pregunta para adultos y, si se acierta, [action]. Evita dobles toques.
  Future<void> _gated(BuildContext context, Future<void> Function() action) async {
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
              isSpanish ? 'Este código no es válido.' : 'This code is not valid.',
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
          decoration: InputDecoration(hintText: isSpanish ? 'Escribe tu código' : 'Enter your code'),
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

  Future<void> _runPurchase(BuildContext context, Future<bool> Function() buy) async {
      // Show a loading overlay
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const PopScope(
          canPop: false,
          child: Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF7C3AED)),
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
              isSpanish ? '¡Gracias por hacerte Premium!' : 'Thank you for upgrading to Premium!',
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
              isSpanish ? 'La compra no se pudo completar.' : 'The purchase could not be completed.',
              style: GoogleFonts.readexPro(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
  }

  Future<void> _handleRestore(BuildContext context, PremiumProvider provider) async {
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
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF7C3AED)),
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
              isSpanish ? '¡Compras restauradas con éxito!' : 'Purchases restored successfully!',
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
              isSpanish ? 'No se encontraron compras premium anteriores.' : 'No previous premium purchases found.',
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

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<PremiumProvider>(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final isSpanish = languageCode == 'es';

    final mediaQuery = MediaQuery.of(context);
    final isWide = mediaQuery.size.width >= 768;

    // Title / Header Texts
    final headerTitle = isSpanish ? 'Hazte Premium' : 'Upgrade to Premium';
    final headerSubtitle = isSpanish 
        ? 'Desbloquea la experiencia completa de Abuela Meraki' 
        : 'Unlock the full Abuela Meraki experience';

    // Benefits list. Solo lo que la app hace de verdad: nada de "sin anuncios"
    // (ya no hay publicidad) ni "modo offline" (nunca existio).
    final List<Map<String, String>> benefits = [
      {
        'title': isSpanish ? 'Acceso a todos los cuentos' : 'Access to every story',
        'desc': isSpanish ? 'Escucha y lee todos los cuentos disponibles, sin límite semanal' : 'Listen and read every available story, with no weekly limit',
        'icon': 'auto_awesome',
      },
      {
        'title': isSpanish ? 'Apoya a Abuela Meraki' : 'Support Abuela Meraki',
        'desc': isSpanish ? 'Ayúdanos a crear más cuentos mágicos para niños' : 'Help us create more magical tales for children',
        'icon': 'favorite',
      },
    ];

    // Determine the monthly package. Sin precio real de la tienda no se
    // inventa ninguno: habia un mock de $1.99 que se pintaba cuando fallaban
    // las offerings, y eso es exactamente lo que vio App Review mientras el
    // precio de verdad era otro.
    Package? monthlyPackage;
    Package? annualPackage;
    String? formattedPrice;

    if (provider.offerings != null && provider.offerings!.current != null) {
      monthlyPackage = provider.offerings!.current!.monthly;
      annualPackage = provider.offerings!.current!.annual;
    }
    // Plan marcado: el anual salvo que se haya elegido el mensual (o no exista).
    final selectedPackage = _chooseMonthly
        ? (monthlyPackage ?? annualPackage)
        : (annualPackage ?? monthlyPackage);
    if (monthlyPackage != null) {
      formattedPrice = monthlyPackage.storeProduct.priceString;
    }

    final priceText = formattedPrice == null
        ? null
        : (isSpanish ? '$formattedPrice / mes' : '$formattedPrice / month');

    return Scaffold(
      backgroundColor: const Color(0xFF0B0914), // Deep premium dark background
      // Sin AppBar nadie pide el color de los iconos: el fondo es siempre oscuro.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
        ),
        child: SafeArea(
        child: Stack(
          children: [
            // Background glowing gradient blobs
            Positioned(
              top: -100,
              right: -100,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF7C3AED).withOpacity(0.15),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withOpacity(0.15),
                      blurRadius: 100,
                      spreadRadius: 50,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: -50,
              left: -100,
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF6366F1).withOpacity(0.1),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withOpacity(0.1),
                      blurRadius: 100,
                      spreadRadius: 50,
                    ),
                  ],
                ),
              ),
            ),
            
            // Close Button
            Positioned(
              top: 16,
              left: 16,
              child: ClipOval(
                child: Material(
                  color: const Color(0xFF1E1B4B).withOpacity(0.6),
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ),

            // Main Content
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                children: [
                  const SizedBox(height: 60), // Space for close button
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        children: [
                          // Header
                          Text(
                            headerTitle,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: isWide ? 38 : 30,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            headerSubtitle,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.readexPro(
                              color: const Color(0xFF94A3B8),
                              fontSize: isWide ? 18 : 15,
                            ),
                          ),
                          const SizedBox(height: 32),

                          // Responsive content block
                          isWide
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 5,
                                      child: _buildBenefitsList(benefits),
                                    ),
                                    const SizedBox(width: 32),
                                    Expanded(
                                      flex: 4,
                                      child: _buildPurchaseCard(
                                        context: context,
                                        provider: provider,
                                        monthlyPackage: monthlyPackage,
                                        annualPackage: annualPackage,
                                        selectedPackage: selectedPackage,
                                        formattedPrice: formattedPrice,
                                        priceText: priceText,
                                        isSpanish: isSpanish,
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  children: [
                                    _buildBenefitsList(benefits),
                                    const SizedBox(height: 24),
                                    _buildPurchaseCard(
                                      context: context,
                                      provider: provider,
                                      monthlyPackage: monthlyPackage,
                                      annualPackage: annualPackage,
                                      selectedPackage: selectedPackage,
                                      formattedPrice: formattedPrice,
                                      priceText: priceText,
                                      isSpanish: isSpanish,
                                    ),
                                  ],
                                ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      )),
    );
  }

  Widget _buildBenefitsList(List<Map<String, String>> benefits) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: benefits.map((benefit) {
        IconData iconData = Icons.star;
        if (benefit['icon'] == 'favorite') iconData = Icons.favorite;
        if (benefit['icon'] == 'auto_awesome') iconData = Icons.auto_awesome;

        return Padding(
          padding: const EdgeInsets.only(bottom: 20.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1E1B4B).withOpacity(0.8),
                  border: Border.all(color: const Color(0xFF4338CA).withOpacity(0.6)),
                ),
                child: Icon(
                  iconData,
                  color: const Color(0xFF818CF8),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      benefit['title'] ?? '',
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      benefit['desc'] ?? '',
                      style: GoogleFonts.readexPro(
                        color: const Color(0xFF94A3B8),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPurchaseCard({
    required BuildContext context,
    required PremiumProvider provider,
    required Package? monthlyPackage,
    required Package? annualPackage,
    required Package? selectedPackage,
    required String? formattedPrice,
    required String? priceText,
    required bool isSpanish,
  }) {
    final store =
        defaultTargetPlatform == TargetPlatform.android ? 'Google Play' : 'Apple';
    if (provider.isPremium) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: const Color(0xFF1E1B4B).withOpacity(0.4),
          border: Border.all(color: const Color(0xFF22C55E).withOpacity(0.5)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: Color(0xFF22C55E),
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              isSpanish ? '¡Ya eres miembro Premium!' : 'You are already a Premium member!',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSpanish
                  ? 'Disfruta de todos los beneficios premium en tu dispositivo.'
                  : 'Enjoy all premium features on your device.',
              textAlign: TextAlign.center,
              style: GoogleFonts.readexPro(
                color: const Color(0xFF94A3B8),
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    if (provider.isLoadingOfferings) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF7C3AED)),
        ),
      );
    }

    final isPreviewOnly = kIsWeb || selectedPackage == null;
    final isAnnual = selectedPackage != null && selectedPackage == annualPackage;
    final trialDays = selectedPackage == null ? null : provider.trialDaysFor(selectedPackage);
    final planPrice = selectedPackage == null
        ? ''
        : isSpanish
            ? '${selectedPackage.storeProduct.priceString} / ${isAnnual ? 'año' : 'mes'}'
            : '${selectedPackage.storeProduct.priceString} / ${isAnnual ? 'year' : 'month'}';
    // Guideline 3.1.2: si hay prueba, decir cuánto dura y qué se cobra después.
    final trialLegal = trialDays == null
        ? ''
        : isSpanish
            ? 'Incluye una prueba gratuita de $trialDays días: si no la cancelas antes de que termine, se cobrará $planPrice. '
            : 'Includes a $trialDays-day free trial: unless you cancel before it ends, you will be charged $planPrice. ';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: const Color(0xFF1E1B4B).withOpacity(0.4),
        border: Border.all(color: const Color(0xFF4338CA).withOpacity(0.8)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Crown design
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFFC7D2FE)],
              ),
            ),
            child: const Icon(
              Icons.workspace_premium,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(height: 16),
          
          // Package details
          if (annualPackage == null) ...[
            Text(
              isSpanish ? 'Suscripción Mensual' : 'Monthly Subscription',
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (priceText != null)
              Text(
                priceText,
                style: GoogleFonts.outfit(
                  color: const Color(0xFF818CF8),
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ] else ...[
            _buildPlanCard(
              selected: isAnnual,
              onTap: () => setState(() => _chooseMonthly = false),
              title: isSpanish ? 'Anual' : 'Yearly',
              price: isSpanish
                  ? '${annualPackage.storeProduct.priceString} / año'
                  : '${annualPackage.storeProduct.priceString} / year',
              detail: annualPackage.storeProduct.pricePerMonthString == null
                  ? null
                  : (isSpanish
                      ? 'Solo ${annualPackage.storeProduct.pricePerMonthString} al mes'
                      : 'Only ${annualPackage.storeProduct.pricePerMonthString} a month'),
              badge: _savingsBadge(monthlyPackage, annualPackage, isSpanish),
            ),
            if (monthlyPackage != null) ...[
              const SizedBox(height: 12),
              _buildPlanCard(
                selected: !isAnnual,
                onTap: () => setState(() => _chooseMonthly = true),
                title: isSpanish ? 'Mensual' : 'Monthly',
                price: isSpanish
                    ? '${monthlyPackage.storeProduct.priceString} / mes'
                    : '${monthlyPackage.storeProduct.priceString} / month',
              ),
            ],
          ],
          const SizedBox(height: 16),

          if (isPreviewOnly && kIsWeb)
            Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Text(
                isSpanish
                    ? 'Nota: Las compras en la aplicación no están soportadas en Web. Mostrando vista previa.'
                    : 'Note: In-app purchases are not supported on Web. Showing preview.',
                textAlign: TextAlign.center,
                style: GoogleFonts.readexPro(
                  color: const Color(0xFFF59E0B),
                  fontSize: 12,
                ),
              ),
            ),

          if (isPreviewOnly && !kIsWeb)
            Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Text(
                isSpanish
                    ? 'No se pudieron cargar los precios actualizados. Por favor, comprueba tu conexión.'
                    : 'Failed to load live store prices. Please check your connection.',
                textAlign: TextAlign.center,
                style: GoogleFonts.readexPro(
                  color: const Color(0xFFEF4444),
                  fontSize: 12,
                ),
              ),
            ),

          if (trialDays != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                isSpanish
                    ? '$trialDays días gratis, después $planPrice'
                    : '$trialDays days free, then $planPrice',
                textAlign: TextAlign.center,
                style: GoogleFonts.readexPro(
                  color: const Color(0xFF34D399),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),

          // Purchase Button
          InkWell(
            onTap: isPreviewOnly
                ? null
                : () => _handlePurchase(context, provider, selectedPackage),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: isPreviewOnly
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFF7C3AED), Color(0xFF6366F1)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                color: isPreviewOnly ? Colors.grey.withOpacity(0.2) : null,
              ),
              alignment: Alignment.center,
              child: Text(
                isSpanish ? 'Obtener Premium' : 'Get Premium',
                style: GoogleFonts.outfit(
                  color: isPreviewOnly ? Colors.white38 : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),

          TextButton(
            onPressed: isPreviewOnly ? null : () => _handleCode(context, provider),
            child: Text(
              isSpanish ? '¿Tienes un código?' : 'Have a code?',
              style: GoogleFonts.readexPro(
                color: isPreviewOnly ? Colors.white38 : Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),

          // Restore Purchases Button
          TextButton(
            onPressed: isPreviewOnly
                ? null
                : () => _handleRestore(context, provider),
            child: Text(
              isSpanish ? 'Restaurar Compras' : 'Restore Purchases',
              style: GoogleFonts.readexPro(
                color: isPreviewOnly ? Colors.white38 : const Color(0xFFC7D2FE),
                fontWeight: FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ),

          // Guideline 3.1.2(c): duracion, renovacion y enlaces legales tienen
          // que estar en el propio flujo de compra, no solo en la ficha.
          const Divider(height: 32, color: Color(0xFF312E81)),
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
            style: GoogleFonts.readexPro(
              color: const Color(0xFF94A3B8),
              fontSize: 11,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          SubscriptionLegalLinks(
            isSpanish: isSpanish,
            color: const Color(0xFFC7D2FE),
          ),
        ],
      ),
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
    String? detail,
    String? badge,
  }) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected ? const Color(0xFF4338CA).withValues(alpha: 0.25) : null,
            border: Border.all(
              color: selected ? const Color(0xFF818CF8) : const Color(0xFF312E81),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: const Color(0xFF818CF8),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: const Color(0xFF7C3AED),
                            ),
                            child: Text(
                              badge,
                              style: GoogleFonts.readexPro(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      price,
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF818CF8),
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail,
                        style: GoogleFonts.readexPro(
                          color: const Color(0xFF94A3B8),
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
