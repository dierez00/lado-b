import 'package:material_ui/material_ui.dart';

import '../core/network/api_client.dart';

/// Loading, empty and error states shared by every screen that fetches data.
class StateMessage extends StatelessWidget {
  const StateMessage.loading(this.message, {super.key})
    : error = null,
      retry = null,
      _icon = null,
      _loading = true;

  const StateMessage.empty(this.message, {super.key})
    : error = null,
      retry = null,
      _icon = Icons.inbox_outlined,
      _loading = false;

  /// A network [ApiFailure] never reached the server, so it is shown as an
  /// offline problem. [message] wins for other failures.
  const StateMessage.error({super.key, this.message, this.error, this.retry})
    : _icon = null,
      _loading = false;

  final String? message;
  final Object? error;
  final VoidCallback? retry;
  final IconData? _icon;
  final bool _loading;

  static bool isOffline(Object? error) =>
      error is ApiFailure && error.code == ApiFailure.network;

  @override
  Widget build(BuildContext context) {
    if (_loading) return LinearProgressIndicator(semanticsLabel: message);
    final offline = isOffline(error);
    final text = offline
        ? 'You seem to be offline. Check your connection and try again.'
        : message ??
              (error is ApiFailure
                  ? (error as ApiFailure).message
                  : 'This content could not be loaded.');
    final color = _icon == null ? Theme.of(context).colorScheme.error : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            liveRegion: _icon == null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    _icon ?? (offline ? Icons.cloud_off : Icons.error_outline),
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
              ],
            ),
          ),
          if (retry != null)
            TextButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
