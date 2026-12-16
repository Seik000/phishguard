import 'package:material_ui/material_ui.dart';

import '../models/case_file.dart';
import '../theme/app_theme.dart';

/// 0-100 risk bar that fills on build, so a new verdict reads as a change
/// rather than a static number.
class RiskMeter extends StatelessWidget {
  const RiskMeter({super.key, required this.score, required this.verdict});

  final int score;
  final Verdict verdict;

  @override
  Widget build(BuildContext context) {
    final Color colour = AppTheme.verdictColor(verdict);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: score.toDouble()),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (BuildContext context, double value, Widget? _) => Text(
                value.round().toString(),
                style: TextStyle(
                  fontSize: 40,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: colour,
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 4),
              child: Text('/100 risk',
                  style: TextStyle(fontSize: 12, color: AppTheme.muted)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: (score / 100).clamp(0, 1)),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (BuildContext context, double value, Widget? _) =>
                LinearProgressIndicator(
              value: value,
              minHeight: 8,
              backgroundColor: AppTheme.line,
              valueColor: AlwaysStoppedAnimation<Color>(colour),
            ),
          ),
        ),
      ],
    );
  }
}
