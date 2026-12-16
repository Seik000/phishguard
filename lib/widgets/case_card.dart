import 'package:material_ui/material_ui.dart';

import '../models/case_file.dart';
import '../models/indicator.dart';
import '../theme/app_theme.dart';
import '../utils/time_ago.dart';
import 'verdict_badge.dart';

/// One row in the triage queue.
class CaseCard extends StatelessWidget {
  const CaseCard({
    super.key,
    required this.caseFile,
    required this.onTap,
    this.showReporter = false,
  });

  final CaseFile caseFile;
  final VoidCallback onTap;

  /// Analysts see the whole queue, so each row says who reported the case.
  /// A reporter is looking at their own cases and does not need the label.
  final bool showReporter;

  @override
  Widget build(BuildContext context) {
    final Color colour = AppTheme.verdictColor(caseFile.verdict);
    final String? host = caseFile.indicators
        .where((Indicator i) => i.host.isNotEmpty)
        .map((Indicator i) => i.host)
        .firstOrNull;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.line),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 4,
                  height: 46,
                  decoration: BoxDecoration(
                    color: colour,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        caseFile.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFE7EDF7),
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          VerdictBadge(verdict: caseFile.verdict, compact: true),
                          const SizedBox(width: 8),
                          Text(
                            '${caseFile.riskScore}/100',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (host != null) ...<Widget>[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                host,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.muted,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          const Icon(Icons.schedule_rounded,
                              size: 13, color: AppTheme.muted),
                          const SizedBox(width: 4),
                          Text(
                            timeAgo(caseFile.createdAt),
                            style: const TextStyle(
                                fontSize: 11.5, color: AppTheme.muted),
                          ),
                          if (showReporter) ...<Widget>[
                            const SizedBox(width: 12),
                            const Icon(Icons.person_outline_rounded,
                                size: 13, color: AppTheme.muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                caseFile.ownerName.isEmpty
                                    ? 'reporter'
                                    : caseFile.ownerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11.5, color: AppTheme.muted),
                              ),
                            ),
                          ],
                          if (caseFile.status != CaseStatus.open) ...<Widget>[
                            const SizedBox(width: 12),
                            Text(
                              CaseStatus.label(caseFile.status),
                              style: const TextStyle(
                                  fontSize: 11.5, color: AppTheme.muted),
                            ),
                          ],
                          if (caseFile.commentCount > 0) ...<Widget>[
                            const SizedBox(width: 12),
                            const Icon(Icons.forum_outlined,
                                size: 13, color: AppTheme.muted),
                            const SizedBox(width: 4),
                            Text(
                              '${caseFile.commentCount}',
                              style: const TextStyle(
                                  fontSize: 11.5, color: AppTheme.muted),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
