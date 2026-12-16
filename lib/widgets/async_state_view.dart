import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The four states every network-backed screen needs: loading, empty, error
/// with a retry, and content.
class AsyncStateView extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.isLoading,
    required this.isEmpty,
    required this.errorMessage,
    required this.onRetry,
    required this.child,
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage = '',
    this.emptyIcon = Icons.inbox_outlined,
    this.loadingLabel = 'Loading',
  });

  final bool isLoading;
  final bool isEmpty;
  final String? errorMessage;
  final VoidCallback onRetry;
  final Widget child;
  final String emptyTitle;
  final String emptyMessage;
  final IconData emptyIcon;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (isLoading) {
      return _centred(
        key: const ValueKey<String>('loading'),
        children: <Widget>[
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: 14),
          Text(loadingLabel, style: const TextStyle(color: AppTheme.muted)),
        ],
      );
    }
    final String? error = errorMessage;
    if (error != null) {
      return _centred(
        key: const ValueKey<String>('error'),
        children: <Widget>[
          const Icon(Icons.cloud_off_rounded, color: AppTheme.warn, size: 34),
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFE7EDF7), height: 1.4),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      );
    }
    if (isEmpty) {
      return _centred(
        key: const ValueKey<String>('empty'),
        children: <Widget>[
          Icon(emptyIcon, color: AppTheme.muted, size: 34),
          const SizedBox(height: 12),
          Text(
            emptyTitle,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFFE7EDF7),
            ),
          ),
          if (emptyMessage.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.muted, height: 1.4),
            ),
          ],
        ],
      );
    }
    return KeyedSubtree(key: const ValueKey<String>('content'), child: child);
  }

  Widget _centred({required Key key, required List<Widget> children}) {
    return Center(
      key: key,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}
