import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '/backend/backend.dart';
import '/services/subscription_service.dart';
import '/services/weekly_read_limit_service.dart';

const _night = Color(0xFF121814);
const _surface = Color(0xFF1C2620);
const _handle = Color(0xFF3A4A3F);
const _cream = Color(0xFFF3EDE0);
const _soft = Color(0xFFC9D3CA);
const _amber = Color(0xFFE8A33D);
const _ink = Color(0xFF1A1408);

/// Aviso de límite semanal: portadas de los cuentos gratis ya abiertos y la del
/// que se queda con candado. Devuelve true si quieren ver Premium.
Future<bool?> showWeeklyLimitSheet(BuildContext context, TalesRecord locked) {
  return showModalBottomSheet<bool>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true,
    backgroundColor: _surface,
    barrierColor: const Color(0x9E080A09),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _WeeklyLimitSheet(locked: locked),
  );
}

class _WeeklyLimitSheet extends StatefulWidget {
  const _WeeklyLimitSheet({required this.locked});
  final TalesRecord locked;

  @override
  State<_WeeklyLimitSheet> createState() => _WeeklyLimitSheetState();
}

class _WeeklyLimitSheetState extends State<_WeeklyLimitSheet> {
  late final Future<List<String>> _readCovers = _loadReadCovers();

  Future<List<String>> _loadReadCovers() async {
    final ids = await WeeklyReadLimitService().readTaleIdsThisWeek();
    if (ids.isEmpty) return const [];
    final snap = await TalesRecord.collection
        .where('tale_id', whereIn: ids.take(10).toList())
        .get();
    final covers = <int, String>{};
    for (final t in snap.docs.map(TalesRecord.fromSnapshot)) {
      if (t.lang == widget.locked.lang && t.imageUrl640px.isNotEmpty) {
        covers[t.taleId] = t.imageUrl640px;
      }
    }
    return covers.values.take(WeeklyReadLimitService.maxReadsPerWeek).toList();
  }

  @override
  void initState() {
    super.initState();
    // Igual que la pantalla de pago: cargar después del primer frame, porque
    // loadOfferings avisa a los oyentes al instante.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<PremiumProvider>();
      if (provider.offerings == null && !provider.isLoadingOfferings) {
        provider.loadOfferings();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';
    const n = WeeklyReadLimitService.maxReadsPerWeek;
    final provider = context.watch<PremiumProvider>();
    final annual = provider.offerings?.current?.annual ??
        provider.offerings?.current?.monthly;
    final trialDays = annual == null ? null : provider.trialDaysFor(annual);
    final cta = trialDays != null
        ? (es ? 'Probar $trialDays días gratis' : 'Try $trialDays days free')
        : (es ? 'Ver Premium' : 'See Premium');

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _handle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            FutureBuilder<List<String>>(
              future: _readCovers,
              builder: (context, snap) => _CoverRow(
                read: snap.data ?? const [],
                locked: widget.locked.imageUrl640px,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              es ? 'ESTA SEMANA · $n DE $n' : 'THIS WEEK · $n OF $n',
              style: GoogleFonts.nunito(
                color: _amber,
                fontSize: 12,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              es
                  ? 'Ya has abierto los $n cuentos gratis de esta semana'
                  : 'You’ve opened this week’s $n free tales',
              textAlign: TextAlign.center,
              style: GoogleFonts.fraunces(
                color: _cream,
                fontSize: 24,
                height: 1.2,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              es
                  ? 'Puedes volver a ellos cuando quieras. El lunes podrás abrir $n más.'
                  : 'You can go back to them anytime. On Monday you can open $n more.',
              textAlign: TextAlign.center,
              style:
                  GoogleFonts.nunito(color: _soft, fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: _amber.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _amber.withValues(alpha: 0.35)),
              ),
              child: Text(
                es
                    ? 'Con Premium tienes todos los cuentos, uno nuevo cada jueves y cuentos seguidos hasta que se duerma.'
                    : 'With Premium you get every tale, a new one every Thursday, and tales back to back until they fall asleep.',
                style: GoogleFonts.nunito(
                    color: _cream, fontSize: 14, height: 1.5),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: _amber,
                  foregroundColor: _ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: GoogleFonts.nunito(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: Text(cta),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  es
                      ? 'Volver a los de esta semana'
                      : 'Back to this week’s tales',
                  style: GoogleFonts.nunito(
                    color: _cream,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Las portadas abiertas esta semana con un check y la bloqueada con candado.
class _CoverRow extends StatelessWidget {
  const _CoverRow({required this.read, required this.locked});
  final List<String> read;
  final String locked;

  Widget _thumb(String url, {double opacity = 1}) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 70,
          height: 52,
          child: Opacity(
            opacity: opacity,
            child: url.isEmpty
                ? const ColoredBox(color: _night)
                : CachedNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => const ColoredBox(color: _night),
                    errorWidget: (_, __, ___) =>
                        const ColoredBox(color: _night),
                  ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 58,
        child: Wrap(
          spacing: 10,
          children: [
            for (final url in read)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _thumb(url),
                  Positioned(
                    right: -6,
                    bottom: -6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: _amber,
                        shape: BoxShape.circle,
                        border: Border.all(color: _surface, width: 2),
                      ),
                      child: const Icon(Icons.check, size: 13, color: _ink),
                    ),
                  ),
                ],
              ),
            Stack(
              alignment: Alignment.center,
              children: [
                _thumb(locked, opacity: 0.35),
                const Icon(Icons.lock_outline, size: 20, color: _cream),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
