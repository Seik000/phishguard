import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Shown when Firestore answers from its local cache, which is what offline
/// persistence looks like to the user.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.visible, this.onRetry});

  final bool visible;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: visible
          ? Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.warn.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AppTheme.warn.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.wifi_off_rounded,
                      size: 16, color: AppTheme.warn),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Offline. Showing the cases cached on this device.',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFFFCD9A4)),
                    ),
                  ),
                  if (onRetry != null)
                    TextButton(
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.warn,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Retry'),
                    ),
                ],
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}
