import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/case_comment.dart';
import '../models/case_file.dart';
import '../models/case_comment_factory.dart';
import '../models/domain_intel.dart';
import '../models/indicator.dart';
import '../providers/auth_provider.dart';
import '../services/case_repository.dart';
import '../services/meeting_service.dart';
import '../theme/app_theme.dart';
import '../utils/time_ago.dart';
import '../widgets/risk_meter.dart';
import '../widgets/section_card.dart';
import '../widgets/verdict_badge.dart';

/// Screen 4: everything about one case, plus the war-room thread and call.
class CaseDetailScreen extends StatefulWidget {
  const CaseDetailScreen({super.key, required this.caseId});

  final String caseId;

  @override
  State<CaseDetailScreen> createState() => _CaseDetailScreenState();
}

class _CaseDetailScreenState extends State<CaseDetailScreen> {
  final CaseRepository _repository = CaseRepository();
  final MeetingService _meetings = MeetingService();
  final TextEditingController _comment = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send(AuthProvider auth) async {
    final String text = _comment.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _repository.addComment(
        caseId: widget.caseId,
        comment: CaseCommentFactory.build(
          caseId: widget.caseId,
          authorId: auth.user?.uid ?? '',
          authorName: auth.displayName,
          text: text,
        ),
      );
      _comment.clear();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Comment failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _joinCall(CaseFile item, AuthProvider auth) async {
    try {
      await _meetings.join(
        caseId: item.id,
        displayName: auth.displayName,
        email: auth.user?.email,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start the call: $error')),
      );
    }
  }

  Future<void> _setStatus(CaseFile item, String status) async {
    if (item.status == status) return;
    try {
      await _repository.setStatus(item.id, status);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not change the status: $error')),
      );
    }
  }

  Future<void> _assign(CaseFile item, AuthProvider auth) async {
    final String? uid = auth.user?.uid;
    if (uid == null) return;
    try {
      await _repository.assignTo(item.id, uid, auth.displayName);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not assign the case: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Case'),
        actions: <Widget>[
          StreamBuilder<CaseFile>(
            stream: _repository.watchCase(widget.caseId),
            builder: (BuildContext context, AsyncSnapshot<CaseFile> snapshot) {
              final CaseFile? item = snapshot.data;
              if (item == null) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Start the case video call',
                onPressed: () => _joinCall(item, auth),
                icon: const Icon(Icons.video_call_rounded),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<CaseFile>(
          stream: _repository.watchCase(widget.caseId),
          builder: (BuildContext context, AsyncSnapshot<CaseFile> snapshot) {
            if (snapshot.hasError) {
              return _Centred(
                child: Text(
                  'Could not load this case: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFCA5A5)),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const _Centred(
                child: CircularProgressIndicator(strokeWidth: 2.4),
              );
            }
            final CaseFile item = snapshot.data!;
            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double horizontal =
                    constraints.maxWidth >= 900 ? 40 : 18;
                return Column(
                  children: <Widget>[
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                            horizontal, 12, horizontal, 18),
                        children: <Widget>[
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE7EDF7),
                              height: 1.25,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: <Widget>[
                              VerdictBadge(verdict: item.verdict),
                              const SizedBox(width: 10),
                              Text(
                                timeAgo(item.createdAt),
                                style: const TextStyle(
                                    fontSize: 12, color: AppTheme.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SectionCard(
                            title: 'CASE',
                            icon: Icons.assignment_ind_outlined,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                _MetaLine(
                                  label: 'Reported by',
                                  value: item.ownerName.isEmpty
                                      ? 'another analyst'
                                      : item.ownerName,
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: _MetaLine(
                                        label: 'Assigned to',
                                        value: item.assigneeName ??
                                            'nobody yet',
                                      ),
                                    ),
                                    // Only an analyst works the queue, so only
                                    // an analyst can claim a case.
                                    if (auth.isAnalyst &&
                                        item.assigneeId != auth.user?.uid)
                                      TextButton(
                                        onPressed: () => _assign(item, auth),
                                        child: const Text('Assign to me'),
                                      ),
                                  ],
                                ),
                                if (auth.isAnalyst) ...<Widget>[
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: <Widget>[
                                      for (final String value in CaseStatus.all)
                                        ChoiceChip(
                                          label: Text(CaseStatus.label(value)),
                                          selected: item.status == value,
                                          onSelected: (_) =>
                                              _setStatus(item, value),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          SectionCard(
                            title: 'RISK',
                            icon: Icons.speed_rounded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                RiskMeter(
                                  score: item.riskScore,
                                  verdict: item.verdict,
                                ),
                                const SizedBox(height: 14),
                                for (final String reason in item.riskReasons)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                          if (item.hasScreenshot)
                            SectionCard(
                              title: 'EVIDENCE',
                              icon: Icons.image_outlined,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: item.evidenceBase64 != null
                                    ? Image.memory(
                                        base64Decode(item.evidenceBase64!),
                                        height: 220,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            const SizedBox(height: 60),
                                      )
                                    : Image.network(
                                  item.screenshotUrl ??
                                      item.screenshotPath ??
                                      '',
                                  height: 220,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (BuildContext context,
                                      Widget child,
                                      ImageChunkEvent? progress) {
                                    if (progress == null) return child;
                                    return const SizedBox(
                                      height: 220,
                                      child: Center(
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                    );
                                  },
                                  errorBuilder: (_, _, _) => Container(
                                    height: 90,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: AppTheme.ink,
                                      borderRadius: BorderRadius.circular(12),
                                      border:
                                          Border.all(color: AppTheme.line),
                                    ),
                                    child: const Text(
                                      'Screenshot could not be loaded. It is '
                                      'still stored with the case.',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.muted),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (item.indicators.isNotEmpty)
                            SectionCard(
                              title: 'INDICATORS',
                              icon: Icons.link_rounded,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  for (final Indicator indicator
                                      in item.indicators)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 6),
                                      child: Text(
                                        indicator.value,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xFFE7EDF7),
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          if (item.intel.isNotEmpty)
                            SectionCard(
                              title: 'REGISTRY EVIDENCE',
                              icon: Icons.public_rounded,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  for (final DomainIntel intel in item.intel)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                Text(
                                                  intel.domain,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFFE7EDF7),
                                                  ),
                                                ),
                                                Text(
                                                  '${intel.registrar ?? 'registrar unknown'}'
                                                  '${intel.ageDays != null ? ' - ${intel.ageDays} days old' : ''}',
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    color: AppTheme.muted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          SectionCard(
                            title: 'MESSAGE AS RECEIVED',
                            icon: Icons.notes_rounded,
                            child: Text(
                              item.rawText,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFFCBD5E1),
                                height: 1.5,
                              ),
                            ),
                          ),
                          SectionCard(
                            title: 'WAR ROOM',
                            icon: Icons.forum_outlined,
                            child: StreamBuilder<List<CaseComment>>(
                              stream: _repository.watchComments(widget.caseId),
                              builder: (BuildContext context,
                                  AsyncSnapshot<List<CaseComment>> snapshot) {
                                if (snapshot.hasError) {
                                  return const Text(
                                    'The thread could not be loaded.',
                                    style: TextStyle(
                                        color: Color(0xFFFCD9A4),
                                        fontSize: 12.5),
                                  );
                                }
                                if (!snapshot.hasData) {
                                  return const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                    ),
                                  );
                                }
                                final List<CaseComment> comments =
                                    snapshot.data!;
                                if (comments.isEmpty) {
                                  return const Text(
                                    'No notes yet. Add the first one.',
                                    style: TextStyle(
                                        fontSize: 12.5, color: AppTheme.muted),
                                  );
                                }
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    for (final CaseComment comment in comments)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 12),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: <Widget>[
                                            CircleAvatar(
                                              radius: 13,
                                              backgroundColor: AppTheme.accent
                                                  .withValues(alpha: 0.18),
                                              child: Text(
                                                comment.authorName
                                                        .characters
                                                        .first
                                                        .toUpperCase(),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppTheme.accent,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: <Widget>[
                                                  Row(
                                                    children: <Widget>[
                                                      Text(
                                                        comment.authorName,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: Color(
                                                              0xFFE7EDF7),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Text(
                                                        timeAgo(
                                                            comment.createdAt),
                                                        style: const TextStyle(
                                                          fontSize: 10.5,
                                                          color: AppTheme.muted,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    comment.text,
                                                    style: const TextStyle(
                                                      fontSize: 12.5,
                                                      color: Color(0xFFCBD5E1),
                                                      height: 1.4,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.fromLTRB(horizontal, 10, horizontal, 12),
                      decoration: const BoxDecoration(
                        color: AppTheme.ink,
                        border: Border(top: BorderSide(color: AppTheme.line)),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              controller: _comment,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(auth),
                              decoration: const InputDecoration(
                                hintText: 'Add a note to the case',
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _sending ? null : () => _send(auth),
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.accent,
                              foregroundColor: AppTheme.ink,
                            ),
                            icon: _sending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.send_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// One "label: value" line inside the CASE card.
class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 13, color: Color(0xFFCBD5E1)),
        children: <TextSpan>[
          TextSpan(
            text: '$label ',
            style: const TextStyle(color: AppTheme.muted),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _Centred extends StatelessWidget {
  const _Centred({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(padding: const EdgeInsets.all(24), child: child),
      );
}
