import 'package:material_ui/material_ui.dart';

import '../../core/theme/lado_b_theme.dart';
import 'discovery_repository.dart';

const fmLow = 87.5;
const fmHigh = 108.0;

double _frequencyOf(RadioStation station) =>
    (double.tryParse(station.frequency) ?? fmLow).clamp(fmLow, fmHigh);

/// An FM scale with a needle the listener drags. Stations sit at their
/// frequency; releasing snaps to the nearest one and tapping a marker picks it.
/// Screen readers get an adjustable control: increase and decrease move to the
/// next and previous station.
class FmTuner extends StatefulWidget {
  const FmTuner({
    super.key,
    required this.stations,
    required this.selected,
    required this.onSelect,
    required this.onStep,
  });

  final List<RadioStation> stations;
  final RadioStation selected;
  final ValueChanged<RadioStation> onSelect;

  /// Previous (-1) or next (+1) station, for the adjustable semantics.
  final ValueChanged<int> onStep;

  @override
  State<FmTuner> createState() => _FmTunerState();
}

class _FmTunerState extends State<FmTuner> {
  /// The needle frequency while a finger is on it, otherwise null.
  double? _dragging;

  RadioStation _nearest(double frequency) => widget.stations.reduce(
    (a, b) =>
        (_frequencyOf(a) - frequency).abs() <=
            (_frequencyOf(b) - frequency).abs()
        ? a
        : b,
  );

  double _frequencyAt(double dx, double width) =>
      (fmLow + (dx / width).clamp(0.0, 1.0) * (fmHigh - fmLow));

  void _drag(double dx, double width) =>
      setState(() => _dragging = _frequencyAt(dx, width));

  void _release() {
    final at = _dragging;
    setState(() => _dragging = null);
    if (at == null) return;
    final target = _nearest(at);
    if (target.id != widget.selected.id) widget.onSelect(target);
  }

  void _tap(double dx, double width) {
    final tapped = _frequencyAt(dx, width);
    final target = _nearest(tapped);
    final distance =
        (_frequencyOf(target) - tapped).abs() / (fmHigh - fmLow) * width;
    // Forgiving, but only for a marker the finger actually reached.
    if (distance <= 28 && target.id != widget.selected.id) {
      widget.onSelect(target);
    }
  }

  String _describe(RadioStation station) =>
      '${station.name}, ${station.frequency} FM';

  RadioStation _step(int delta) {
    final list = widget.stations;
    final at = list.indexWhere((item) => item.id == widget.selected.id);
    return list[(at + delta) % list.length];
  }

  @override
  Widget build(BuildContext context) {
    final dragging = _dragging;
    final target = dragging ?? _frequencyOf(widget.selected);
    final multiple = widget.stations.length > 1;
    return Semantics(
      container: true,
      slider: true,
      label: 'FM tuner',
      value: _describe(widget.selected),
      increasedValue: multiple ? _describe(_step(1)) : null,
      decreasedValue: multiple ? _describe(_step(-1)) : null,
      onIncrease: multiple ? () => widget.onStep(1) : null,
      onDecrease: multiple ? () => widget.onStep(-1) : null,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _drag(d.localPosition.dx, width),
            onHorizontalDragUpdate: (d) => _drag(d.localPosition.dx, width),
            onHorizontalDragEnd: (_) => _release(),
            onHorizontalDragCancel: _release,
            onTapUp: (d) => _tap(d.localPosition.dx, width),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 22,
                  child: Center(
                    child: Text(
                      dragging == null
                          ? ''
                          : '${dragging.toStringAsFixed(1)} FM',
                      style: const TextStyle(
                        color: LadoBColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: target),
                  // Follow the finger exactly, glide when snapping.
                  duration: dragging == null
                      ? const Duration(milliseconds: 220)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  builder: (context, needle, _) => SizedBox(
                    width: width,
                    height: 44,
                    child: CustomPaint(
                      painter: _Scale(
                        needle: needle,
                        markers: [
                          for (final station in widget.stations)
                            (
                              _frequencyOf(station),
                              station.id == widget.selected.id,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 18,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final station in widget.stations)
                        Positioned(
                          left:
                              (_frequencyOf(station) - fmLow) /
                                  (fmHigh - fmLow) *
                                  width -
                              20,
                          width: 40,
                          child: Text(
                            station.frequency,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            textScaler: TextScaler.noScaling,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Scale extends CustomPainter {
  const _Scale({required this.needle, required this.markers});

  final double needle;

  /// Frequency and whether the marker is the selected station.
  final List<(double, bool)> markers;

  double _x(double frequency, double width) =>
      (frequency - fmLow) / (fmHigh - fmLow) * width;

  @override
  void paint(Canvas canvas, Size size) {
    final rule = Paint()..color = LadoBColors.station.withValues(alpha: .6);
    final base = size.height - 4;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), rule);
    // A tick every 0.5 MHz from 87.5; taller each whole MHz, tallest each 5.
    for (var i = 0; i <= 41; i++) {
      final frequency = fmLow + i * .5;
      final whole = i.isEven;
      final five = whole && ((frequency - fmLow) % 5 == 0);
      canvas.drawLine(
        Offset(_x(frequency, size.width), base),
        Offset(_x(frequency, size.width), base - (five ? 14 : (whole ? 9 : 5))),
        rule,
      );
    }
    for (final (frequency, selected) in markers) {
      canvas.drawCircle(
        Offset(_x(frequency, size.width), base - 22),
        selected ? 6 : 5,
        Paint()
          ..color = selected ? LadoBColors.accent : LadoBColors.station
          ..style = selected ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    final x = _x(needle, size.width);
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, base),
      Paint()
        ..color = LadoBColors.accent
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _Scale old) =>
      old.needle != needle || old.markers.toString() != markers.toString();
}
