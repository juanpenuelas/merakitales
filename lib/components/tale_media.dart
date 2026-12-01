import 'package:flutter/material.dart';

/// Muestra el vídeo o el audio de un cuento. Solo existe un reproductor a la
/// vez: al cambiar, el otro se cierra y deja de sonar.
class TaleMedia extends StatefulWidget {
  const TaleMedia({
    super.key,
    this.video,
    this.audio,
    required this.isSpanish,
  });

  final Widget? video;
  final Widget? audio;
  final bool isSpanish;

  @override
  State<TaleMedia> createState() => _TaleMediaState();
}

class _TaleMediaState extends State<TaleMedia> {
  bool _showVideo = true;

  Widget _option(String label, bool video) {
    final selected = _showVideo == video;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      selectedColor: const Color(0xFF2D5A3D),
      labelStyle: selected ? const TextStyle(color: Colors.white) : null,
      onSelected: (_) => setState(() => _showVideo = video),
    );
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.video;
    final audio = widget.audio;
    if (video == null || audio == null) {
      return video ?? audio ?? const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          children: [
            _option(widget.isSpanish ? 'Vídeo' : 'Video', true),
            _option('Audio', false),
          ],
        ),
        const SizedBox(height: 8),
        KeyedSubtree(
          key: ValueKey(_showVideo),
          child: _showVideo ? video : audio,
        ),
      ],
    );
  }
}
