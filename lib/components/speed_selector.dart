import 'package:flutter/material.dart';

const playbackSpeeds = [1.0, 1.25, 1.5, 1.75, 2.0];

/// Velocidades de reproducción, iguales para el audio y el vídeo.
class SpeedSelector extends StatelessWidget {
  const SpeedSelector({
    super.key,
    required this.value,
    required this.onChanged,
    required this.isSpanish,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final bool isSpanish;

  String _label(double speed) {
    final number = speed == speed.roundToDouble() ? '${speed.toInt()}' : '$speed';
    return '${isSpanish ? number.replaceAll('.', ',') : number}×';
  }

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          for (final speed in playbackSpeeds)
            ChoiceChip(
              label: Text(
                _label(speed),
                semanticsLabel:
                    '${isSpanish ? 'Velocidad' : 'Speed'} ${_label(speed)}',
              ),
              selected: speed == value,
              showCheckmark: false,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              selectedColor: const Color(0xFF2D5A3D),
              labelStyle: speed == value
                  ? const TextStyle(color: Colors.white)
                  : null,
              onSelected: (_) => onChanged(speed),
            ),
        ],
      );
}
