
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../models/case_file.dart';
import '../models/domain_intel.dart';
import '../models/indicator.dart';
import '../services/case_repository.dart';
import '../services/ocr_service.dart';
import '../services/rdap_service.dart';
import '../services/storage_service.dart';
import '../utils/indicator_extractor.dart';
import '../utils/risk_scorer.dart';

enum ScanStage { idle, readingImage, analysing, ready, failed }

/// Drives the "new case" screen: image, on-device OCR, indicator extraction,
/// registry lookups and the verdict.
class ScanProvider extends ChangeNotifier {
  ScanProvider({
    OcrService? ocr,
    RdapService? rdap,
    CaseRepository? repository,
    IndicatorExtractor extractor = const IndicatorExtractor(),
    RiskScorer scorer = const RiskScorer(),
  })  : _ocr = ocr ?? OcrService(),
        _rdap = rdap ?? RdapService(),
        _repository = repository ?? CaseRepository(),
        _extractor = extractor,
        _scorer = scorer;

  final OcrService _ocr;
  final RdapService _rdap;
  final CaseRepository _repository;
  final IndicatorExtractor _extractor;
  final RiskScorer _scorer;
  final ImagePicker _picker = ImagePicker();

  String? _imagePath;
  Uint8List? _imageBytes;
  ScanStage _stage = ScanStage.idle;
  String _text = '';
  String _title = '';
  List<String> _notes = const <String>[];
  List<Indicator> _indicators = const <Indicator>[];
  Map<String, RdapOutcome> _outcomes = <String, RdapOutcome>{};
  RiskAssessment _assessment = RiskAssessment.empty;
  String? _error;
  bool _saving = false;
  String? _evidenceNote;

  String? get imagePath => _imagePath;
  Uint8List? get imageBytes => _imageBytes;
  ScanStage get stage => _stage;
  String get text => _text;
  String get title => _title;
  List<String> get notes => _notes;
  List<Indicator> get indicators => _indicators;
  Map<String, RdapOutcome> get outcomes => _outcomes;
  RiskAssessment get assessment => _assessment;
  String? get error => _error;
  String? get evidenceNote => _evidenceNote;
  bool get saving => _saving;
  bool get canSave => _text.trim().isNotEmpty && !_saving;

  /// Hosts the registry says it has no record of. A name that was never
  /// registered cannot belong to the institution it claims.
  Set<String> get unregisteredHosts => <String>{
        for (final MapEntry<String, RdapOutcome> entry in _outcomes.entries)
          if (entry.value.error?.failure == RdapFailure.notFound) entry.key,
      };

  Map<String, DomainIntel> get intel => <String, DomainIntel>{
        for (final MapEntry<String, RdapOutcome> entry in _outcomes.entries)
          if (entry.value.intel != null) entry.key: entry.value.intel!,
      };

  void setTitle(String value) {
    _title = value;
    notifyListeners();
  }

  /// Re-runs extraction when the analyst edits the text by hand.
  void setText(String value) {
    _text = value;
    _indicators = _extractor.extract(value).indicators;
    _assessment = _scorer.assess(
      text: value,
      indicators: _indicators,
      intel: intel,
      unregisteredHosts: unregisteredHosts,
    );
    notifyListeners();
  }

  Future<void> capture(ImageSource source) async {
    _error = null;
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 70,
      );
      if (picked == null) return;
      _imagePath = picked.path;
      _imageBytes = await picked.readAsBytes();
      notifyListeners();
      await readImage();
    } catch (error) {
      _error = 'Could not open the camera or gallery: $error';
      _stage = ScanStage.failed;
      notifyListeners();
    }
  }

  Future<void> readImage() async {
    final String? path = _imagePath;
    if (path == null) return;
    _stage = ScanStage.readingImage;
    _error = null;
    notifyListeners();
    try {
      final String recognised = await _ocr.readText(path);
      if (recognised.isEmpty) {
        _error = 'No text found in that image. Type or paste the message '
            'instead, or retake the photo closer.';
        _stage = ScanStage.failed;
        notifyListeners();
        return;
      }
      _text = recognised;
      if (_title.trim().isEmpty) {
        _title = _suggestTitle(recognised);
      }
      _stage = ScanStage.idle;
      setText(recognised);
    } catch (error) {
      _error = kIsWeb
          ? 'Text recognition runs on the phone, not in a browser. Type or '
              'paste the message text below and press Analyse indicators.'
          : 'Text recognition failed: $error';
      _stage = ScanStage.failed;
      notifyListeners();
    }
  }

  /// Extracts indicators and asks each registry once.
  Future<void> analyse({bool refreshBootstrap = false}) async {
    if (_text.trim().isEmpty) return;
    _stage = ScanStage.analysing;
    _error = null;
    notifyListeners();

    final ExtractionResult extraction = _extractor.extract(_text);
    _notes = extraction.notes;
    _indicators = extraction.indicators;

    if (extraction.hosts.isEmpty) {
      _outcomes = <String, RdapOutcome>{};
      _assessment = _scorer.assess(
        text: _text,
        indicators: _indicators,
        intel: const <String, DomainIntel>{},
      );
      _stage = ScanStage.ready;
      notifyListeners();
      return;
    }

    try {
      _outcomes = await _rdap.lookupAll(extraction.hosts);
      _assessment = _scorer.assess(
        text: _text,
        indicators: _indicators,
        intel: intel,
        unregisteredHosts: unregisteredHosts,
      );
      _stage = ScanStage.ready;
    } catch (error) {
      _error = 'The registry lookups failed: $error';
      _stage = ScanStage.failed;
    }
    notifyListeners();
  }

  /// Re-queries a single host after a timeout or a network drop.
  Future<void> retryHost(String host, {bool refreshBootstrap = false}) async {
    _outcomes = <String, RdapOutcome>{
      ..._outcomes,
      host: const RdapOutcome.failure(
        RdapException(RdapFailure.timeout, 'Retrying'),
      ),
    };
    notifyListeners();
    final RdapOutcome outcome =
        await _rdap.lookup(host, refreshBootstrap: refreshBootstrap);
    _outcomes = <String, RdapOutcome>{..._outcomes, host: outcome};
    _assessment = _scorer.assess(
      text: _text,
      indicators: _indicators,
      intel: intel,
      unregisteredHosts: unregisteredHosts,
    );
    notifyListeners();
  }

  Future<CaseFile?> save({
    required String uid,
    required String ownerName,
    required StorageService storage,
  }) async {
    if (!canSave) return null;
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      String? screenshotPath;
      String? screenshotUrl;
      String? evidenceBase64;
      final Uint8List? bytes = _imageBytes;
      if (bytes != null && bytes.isNotEmpty) {
        {
          try {
            final ScreenshotUpload upload = await storage.uploadScreenshot(
              uid: uid,
              caseId: 'pending-${DateTime.now().millisecondsSinceEpoch}',
              bytes: bytes,
            );
            screenshotPath = upload.path;
            screenshotUrl = upload.downloadUrl;
          } on StorageUnavailable {
            // Cloud Storage needs the Blaze plan on this project, so the
            // screenshot travels inline with the case instead. Capped in
            // StorageService.inlineBase64 so the document stays under 1 MB.
            evidenceBase64 = await storage.inlineBase64(bytes);
            if (evidenceBase64 == null) {
              _evidenceNote =
                  'Screenshot was too large to keep without Cloud Storage.';
            }
          }
        }
      }
      final DateTime now = DateTime.now().toUtc();
      final CaseFile draft = CaseFile(
        id: '',
        ownerId: uid,
        ownerName: ownerName,
        title: _title.trim().isEmpty ? _suggestTitle(_text) : _title.trim(),
        rawText: _text,
        verdict: _assessment.verdict,
        riskScore: _assessment.score,
        riskReasons: _assessment.reasons,
        indicators: _indicators,
        intel: intel.values.toList(growable: false),
        screenshotPath: screenshotPath,
        screenshotUrl: screenshotUrl,
        evidenceBase64: evidenceBase64,
        createdAt: now,
        updatedAt: now,
      );
      final CaseFile saved = await _repository.createCase(draft);
      _saving = false;
      notifyListeners();
      return saved;
    } catch (error) {
      _error = 'Saving the case failed: $error';
      _saving = false;
      notifyListeners();
      return null;
    }
  }

  void reset() {
    _imagePath = null;
    _imageBytes = null;
    _text = '';
    _title = '';
    _notes = const <String>[];
    _indicators = const <Indicator>[];
    _outcomes = <String, RdapOutcome>{};
    _assessment = RiskAssessment.empty;
    _error = null;
    _stage = ScanStage.idle;
    _saving = false;
    notifyListeners();
  }

  static String _suggestTitle(String text) {
    final String flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'Untitled case';
    return flat.length <= 60 ? flat : '${flat.substring(0, 57)}...';
  }

  @override
  void dispose() {
    _ocr.dispose();
    super.dispose();
  }
}
