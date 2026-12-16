
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/case_file.dart';
import '../models/domain_intel.dart';
import '../models/indicator.dart';
import '../providers/auth_provider.dart';
import '../providers/scan_provider.dart';
import '../services/rdap_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/risk_meter.dart';
import '../widgets/section_card.dart';
import '../widgets/verdict_badge.dart';

/// Screen 3: capture a suspicious message, read it on the device, check the
/// links against the registry, file the case.
class NewCaseScreen extends StatefulWidget {
  const NewCaseScreen({super.key});

  @override
  State<NewCaseScreen> createState() => _NewCaseScreenState();
}

class _NewCaseScreenState extends State<NewCaseScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _body = TextEditingController();
  final StorageService _storage = StorageService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ScanProvider>().reset();
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _file(ScanProvider scan) async {
    final AuthProvider auth = context.read<AuthProvider>();
    final String? uid = auth.user?.uid;
    if (uid == null) return;
    final CaseFile? saved = await scan.save(
      uid: uid,
      ownerName: auth.displayName,
      storage: _storage,
    );
    if (!mounted) return;
    if (saved == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(scan.error ?? 'Could not file the case.')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Case filed.')),
    );
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final ScanProvider scan = context.watch<ScanProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('New case'),
        actions: <Widget>[
          if (scan.imagePath != null || scan.text.isNotEmpty)
            TextButton(
              onPressed: () {
                scan.reset();
                _title.clear();
                _body.clear();
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double horizontal = constraints.maxWidth >= 900 ? 40 : 18;
            return ListView(
              padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 32),
              children: <Widget>[
                SectionCard(
                  title: 'EVIDENCE',
                  icon: Icons.image_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (scan.imageBytes != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            scan.imageBytes!,
                            height: 180,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      if (scan.imageBytes != null) const SizedBox(height: 12),
                      if (kIsWeb)
                        const Text(
                          'Reading a photo needs the phone app (on-device text '
                          'recognition). In the browser, paste the message text '
                          'below and press Analyse indicators.',
                          style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
                        ),
                      if (!kIsWeb)
                        Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: scan.stage == ScanStage.readingImage
                                  ? null
                                  : () => scan.capture(ImageSource.camera),
                              icon: const Icon(Icons.photo_camera_outlined,
                                  size: 18),
                              label: const Text('Camera'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: scan.stage == ScanStage.readingImage
                                  ? null
                                  : () => scan.capture(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_outlined,
                                  size: 18),
                              label: const Text('Gallery'),
                            ),
                          ),
                        ],
                      ),
                      if (scan.stage == ScanStage.readingImage) ...<Widget>[
                        const SizedBox(height: 12),
                        const Row(
                          children: <Widget>[
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Reading the text on the device...',
                              style: TextStyle(
                                  fontSize: 12.5, color: AppTheme.muted),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                SectionCard(
                  title: 'MESSAGE',
                  icon: Icons.notes_rounded,
                  child: Column(
                    children: <Widget>[
                      TextField(
                        controller: _title,
                        onChanged: scan.setTitle,
                        decoration: const InputDecoration(
                          labelText: 'Case title',
                          hintText: 'e.g. Fake HBL login page',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _body,
                        minLines: 6,
                        maxLines: 14,
                        onChanged: scan.setText,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          labelText: 'Message text',
                          alignLabelWithHint: true,
                          hintText:
                              'Paste the message, or photograph it above and '
                              'the text lands here.',
                        ),
                      ),
                      if (scan.notes.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        for (final String note in scan.notes)
                          Row(
                            children: <Widget>[
                              const Icon(Icons.auto_fix_high_rounded,
                                  size: 13, color: AppTheme.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  note,
                                  style: const TextStyle(
                                      fontSize: 11.5, color: AppTheme.muted),
                                ),
                              ),
                            ],
                          ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: scan.text.trim().isEmpty ||
                                scan.stage == ScanStage.analysing
                            ? null
                            : () => scan.analyse(),
                        icon: scan.stage == ScanStage.analysing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.travel_explore_rounded, size: 18),
                        label: Text(scan.stage == ScanStage.analysing
                            ? 'Checking registries...'
                            : 'Analyse indicators'),
                      ),
                    ],
                  ),
                ),
                if (scan.error != null)
                  _ErrorNote(
                    message: scan.error!,
                    onRetry: () => scan.analyse(),
                  ),
                if (scan.stage == ScanStage.ready) ...<Widget>[
                  SectionCard(
                    title: 'VERDICT',
                    icon: Icons.gavel_rounded,
                    trailing: VerdictBadge(verdict: scan.assessment.verdict),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        RiskMeter(
                          score: scan.assessment.score,
                          verdict: scan.assessment.verdict,
                        ),
                        const SizedBox(height: 14),
                        for (final String reason in scan.assessment.reasons)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Padding(
                                  padding: EdgeInsets.only(top: 6),
                                  child: Icon(Icons.circle,
                                      size: 5, color: AppTheme.muted),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    reason,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFFCBD5E1),
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (scan.indicators.isNotEmpty)
                    SectionCard(
                      title: 'INDICATORS',
                      icon: Icons.link_rounded,
                      child: Column(
                        children: <Widget>[
                          for (final Indicator indicator in scan.indicators)
                            _IndicatorRow(indicator: indicator),
                        ],
                      ),
                    ),
                  if (scan.outcomes.isNotEmpty)
                    SectionCard(
                      title: 'REGISTRY EVIDENCE',
                      icon: Icons.public_rounded,
                      child: Column(
                        children: <Widget>[
                          for (final MapEntry<String, RdapOutcome> entry
                              in scan.outcomes.entries)
                            _DomainRow(
                              host: entry.key,
                              outcome: entry.value,
                              onRetry: () => scan.retryHost(entry.key),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed: scan.canSave ? () => _file(scan) : null,
                    icon: scan.saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_alt_rounded, size: 18),
                    label: Text(scan.saving ? 'Filing...' : 'File this case'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _IndicatorRow extends StatelessWidget {
  const _IndicatorRow({required this.indicator});

  final Indicator indicator;

  @override
  Widget build(BuildContext context) {
    IconData icon;
    switch (indicator.type) {
      case IndicatorType.url:
        icon = Icons.link_rounded;
      case IndicatorType.email:
        icon = Icons.alternate_email_rounded;
      case IndicatorType.domain:
        icon = Icons.dns_outlined;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 15, color: AppTheme.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              indicator.value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFFE7EDF7),
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DomainRow extends StatelessWidget {
  const _DomainRow({
    required this.host,
    required this.outcome,
    required this.onRetry,
  });

  final String host;
  final RdapOutcome outcome;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final DomainIntel? intel = outcome.intel;
    final RdapException? error = outcome.error;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.ink.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  host,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE7EDF7),
                  ),
                ),
              ),
              if (intel != null && intel.ageDays != null)
                Text(
                  intel.ageDays == 0
                      ? 'registered today'
                      : '${intel.ageDays} days old',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: intel.ageDays! < 90 ? AppTheme.danger : AppTheme.safe,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (intel != null) ...<Widget>[
            Text(
              intel.registrar ?? 'Registrar not published',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
            if (intel.registeredAt != null)
              Text(
                'Registered ${intel.registeredAt!.toIso8601String().split('T').first}'
                '${intel.queriedVia != null ? ' via ${intel.queriedVia}' : ''}',
                style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
          ] else if (error != null) ...<Widget>[
            Text(
              error.userMessage,
              style: const TextStyle(
                  fontSize: 11.5, color: Color(0xFFFCD9A4), height: 1.35),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: const Text('Retry this domain'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: EdgeInsets.zero,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            message,
            style: const TextStyle(color: Color(0xFFFCA5A5), height: 1.4),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
