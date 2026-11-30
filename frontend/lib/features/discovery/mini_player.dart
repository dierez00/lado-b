import 'package:material_ui/material_ui.dart';

import '../../core/theme/lado_b_theme.dart';
import 'live_radio.dart';

/// Persistent player shown above the bottom navigation while a station is on.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.radio, required this.onOpen});

  final LiveRadio radio;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: radio,
    builder: (context, _) {
      final station = radio.station;
      if (!radio.isActive || station == null) return const SizedBox.shrink();
      final stream = radio.stream;
      final detail = switch (radio.state) {
        LiveState.connecting => 'Connecting…',
        LiveState.live => radio.nowPlaying ?? station.name,
        LiveState.error => 'Could not play this station.',
        LiveState.idle => '',
      };
      return Material(
        color: LadoBColors.surface,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                    child: Semantics(
                      liveRegion: true,
                      label:
                          'Radio, ${station.name}. $detail. Open the ON AIR tab.',
                      excludeSemantics: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${station.name} · ${station.frequency} FM',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (stream != null && radio.state == LiveState.live)
                            Text(
                              'Streaming ${stream.provider}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (radio.state == LiveState.error)
                TextButton(onPressed: radio.retry, child: const Text('Retry')),
              if (radio.canSkip) ...[
                IconButton(
                  tooltip: 'Previous station',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.skip_previous),
                  onPressed: () => radio.skip(-1),
                ),
                IconButton(
                  tooltip: 'Next station',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.skip_next),
                  onPressed: () => radio.skip(1),
                ),
              ],
              IconButton(
                tooltip: 'Stop radio',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.stop_circle_outlined),
                onPressed: radio.stop,
              ),
            ],
          ),
        ),
      );
    },
  );
}
