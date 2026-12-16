import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/case_file.dart';
import '../providers/auth_provider.dart';
import '../providers/cases_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/async_state_view.dart';
import '../widgets/case_card.dart';
import '../widgets/offline_banner.dart';
import 'case_detail_screen.dart';
import 'new_case_screen.dart';

/// Screen 2: the live triage queue.
class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  String? _watchedUid;
  bool? _watchedAsAnalyst;

  /// The role arrives with the profile document, after the first frame. If the
  /// subscription is built before it lands, a reporter query is left running
  /// while the header already says "Triage queue", which is an analyst staring
  /// at an empty list. So re-subscribe whenever the resolved role changes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AuthProvider auth = Provider.of<AuthProvider>(context);
    final String? uid = auth.user?.uid;
    // Nothing is subscribed until the role is known, so the first query is the
    // right one and there is no re-subscribe to get wrong.
    if (uid == null || !auth.profileReady) return;
    if (uid == _watchedUid && auth.isAnalyst == _watchedAsAnalyst) return;
    _watchedUid = uid;
    _watchedAsAnalyst = auth.isAnalyst;
    context.read<CasesProvider>().watch(uid, asAnalyst: auth.isAnalyst);
  }

  Future<void> _openNewCase() async {
    await Navigator.of(context).push<CaseFile>(
      MaterialPageRoute<CaseFile>(
        builder: (_) => const NewCaseScreen(),
      ),
    );
    if (!mounted) return;
    final AuthProvider auth = context.read<AuthProvider>();
    final String? uid = auth.user?.uid;
    if (uid != null) {
      context.read<CasesProvider>().watch(uid, asAnalyst: auth.isAnalyst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CasesProvider cases = context.watch<CasesProvider>();
    final AuthProvider auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(auth.isAnalyst ? 'Triage queue' : 'My reports'),
            Text(
              auth.displayName,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh',
            onPressed: cases.retry,
            icon: const Icon(Icons.refresh_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (String value) {
              if (value == 'signout') context.read<AuthProvider>().signOut();
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                enabled: false,
                child: Text(
                  auth.user?.email ?? 'Signed in',
                  style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'signout',
                child: Text('Sign out'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewCase,
        backgroundColor: AppTheme.accent,
        foregroundColor: AppTheme.ink,
        icon: const Icon(Icons.add_a_photo_rounded),
        label: const Text('New case'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppTheme.accent,
          backgroundColor: AppTheme.panel,
          onRefresh: () async => cases.retry(),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double horizontal =
                  constraints.maxWidth >= 900 ? 40 : 18;
              return AsyncStateView(
                isLoading:
                    !auth.profileReady || cases.state == QueueState.loading,
                isEmpty: cases.state == QueueState.empty,
                errorMessage: cases.state == QueueState.error
                    ? cases.error
                    : null,
                onRetry: cases.retry,
                loadingLabel: auth.profileReady
                    ? 'Syncing cases'
                    : 'Loading your profile',
                emptyIcon: Icons.verified_user_outlined,
                emptyTitle: auth.isAnalyst
                    ? 'The queue is empty'
                    : 'You have not reported anything yet',
                emptyMessage: auth.isAnalyst
                    ? 'Nothing has been filed yet. Cases filed by reporters '
                        'land here for triage.'
                    : 'Report a suspicious message and PhishGuard checks every '
                        'link in it against the domain registry.',
                child: ListView(
                  padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 96),
                  children: <Widget>[
                    OfflineBanner(visible: cases.isFromCache, onRetry: cases.retry),
                    _SummaryStrip(
                      total: cases.cases.length,
                      hostile: cases.hostileCount,
                    ),
                    const SizedBox(height: 14),
                    for (final CaseFile item in cases.cases)
                      CaseCard(
                        caseFile: item,
                        showReporter: auth.isAnalyst,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => CaseDetailScreen(caseId: item.id),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.total, required this.hostile});

  final int total;
  final int hostile;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _Stat(
            label: 'Cases',
            value: '$total',
            colour: AppTheme.accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Stat(
            label: 'Need action',
            value: '$hostile',
            colour: hostile > 0 ? AppTheme.danger : AppTheme.safe,
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.colour});

  final String label;
  final String value;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: colour,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}
