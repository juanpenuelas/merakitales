import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '/backend/backend.dart';
import '/components/tale_video_player.dart';
import '/pages/continuous_player/continuous_player_page.dart';
import '/pages/subscription_page/subscription_page_widget.dart';
import '/services/subscription_service.dart';

const _prefKey = 'continuous_play_minutes';

/// Entrada a la reproducción continua: tarjeta ancha (home) o botón
/// pequeño (cabecera de sección). Solo Premium; el resto va a suscripción.
class ContinuousPlayButton extends StatelessWidget {
  const ContinuousPlayButton({
    super.key,
    required this.tales,
    required this.compact,
    this.createController = networkVideoController,
  });

  final List<TalesRecord> tales;
  final bool compact;
  final VideoPlayerController Function(Uri) createController;

  Future<void> _onTap(
      BuildContext context, List<TalesRecord> conVideo, bool isSpanish) async {
    if (!context.read<PremiumProvider>().isPremium) {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const SubscriptionPageWidget(source: 'continuo')));
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return;
    final saved = prefs.getInt(_prefKey);
    final minutes = await showModalBottomSheet<int>(
      context: context,
      builder: (_) => _TimeSheet(
        isSpanish: isSpanish,
        initial: const [30, 60, 120].contains(saved) ? saved! : 60,
      ),
    );
    if (minutes == null || !context.mounted) return;
    await prefs.setInt(_prefKey, minutes);
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContinuousPlayerPage(
          tales: conVideo,
          limit: Duration(minutes: minutes),
          isSpanish: isSpanish,
          createController: createController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conVideo = tales.where((t) => t.videoUrl.isNotEmpty).toList();
    if (conVideo.length < 2) return const SizedBox.shrink();
    final isSpanish = Localizations.localeOf(context).languageCode == 'es';
    final isPremium = context.watch<PremiumProvider>().isPremium;
    void tap() => _onTap(context, conVideo, isSpanish);

    if (compact) {
      return Padding(
        padding: const EdgeInsets.only(top: 8.0),
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(8.0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8.0),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.play_circle_fill,
                  color: Colors.white, size: 16.0),
              const SizedBox(width: 6.0),
              Flexible(
                child: Text(isSpanish ? 'Ver seguidos' : 'Play all',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w700)),
              ),
              if (!isPremium) ...[
                const SizedBox(width: 4.0),
                const Text('👑', style: TextStyle(fontSize: 12.0)),
              ],
            ]),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16.0, 10.0, 16.0, 4.0),
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(12.0),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2D5A3D), Color(0xFF1E4030)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12.0),
          ),
          child: Row(children: [
            const Icon(Icons.play_circle_fill,
                color: Color(0xFFE8B04B), size: 30.0),
            const SizedBox(width: 10.0),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      isSpanish ? 'Ver cuentos seguidos' : 'Play tales in a row',
                      style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontSize: 14.0,
                          fontWeight: FontWeight.bold)),
                  Text(
                      isSpanish
                          ? 'Hasta 2 horas, sin tocar nada'
                          : 'Up to 2 hours, hands-free',
                      style: GoogleFonts.plusJakartaSans(
                          color: Colors.white70, fontSize: 11.0)),
                ],
              ),
            ),
            if (!isPremium) const Text('👑', style: TextStyle(fontSize: 20.0)),
          ]),
        ),
      ),
    );
  }
}

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.isSpanish, required this.initial});
  final bool isSpanish;
  final int initial;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _minutes = widget.initial;

  @override
  Widget build(BuildContext context) {
    final es = widget.isSpanish;
    final options = {
      30: '30 min',
      60: es ? '1 hora' : '1 hour',
      120: es ? '2 horas' : '2 hours',
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(es ? '¿Cuánto tiempo?' : 'How long?',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 18.0, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14.0),
          Wrap(spacing: 8.0, children: [
            for (final e in options.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: _minutes == e.key,
                selectedColor: const Color(0xFFE8B04B),
                onSelected: (_) => setState(() => _minutes = e.key),
              ),
          ]),
          const SizedBox(height: 16.0),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2D5A3D),
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, _minutes),
              child: Text(es ? 'Empezar' : 'Start'),
            ),
          ),
        ]),
      ),
    );
  }
}
