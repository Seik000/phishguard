import 'package:material_ui/material_ui.dart';

import '../models/case_file.dart';
import '../theme/app_theme.dart';

/// Small coloured pill: Malicious / Suspicious / Likely benign / Not analysed.
class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.verdict, this.compact = false});

  final Verdict verdict;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color colour = AppTheme.verdictColor(verdict);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 3 : 6,
      ),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colour.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            verdict.label,
            style: TextStyle(
              color: colour,
              fontSize: compact ? 11 : 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
