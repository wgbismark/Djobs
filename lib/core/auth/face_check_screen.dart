import 'dart:async';
import 'dart:io';

import 'package:amplify_face_liveness/amplify_face_liveness.dart';
import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/face_capture_screen.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// The last face-check camera photo, kept in memory only (never written to the phone),
/// so it can be sent as the registration selfie instead of taking another one.
class FaceCheckPhoto {
  static List<int>? _bytes;
  static DateTime? _at;

  /// The photo if it was taken in the last hour of this app session.
  static List<int>? get recent =>
      _at != null && DateTime.now().difference(_at!) < const Duration(hours: 1)
      ? _bytes
      : null;

  static void keep(List<int> bytes) {
    _bytes = List<int>.of(bytes);
    _at = DateTime.now();
  }

  static void clear() {
    _bytes = null;
    _at = null;
  }
}

class FaceCheckPurpose {
  static const registration = 'registration';
  static const booking = 'booking';
  static const work = 'work';
  static const payout = 'payout';
}

typedef FaceLivenessLauncher = Future<void> Function({
  required String sessionId,
  required String region,
  required Json credentials,
});

class _FaceCheckCredentials implements AWSCredentialsProvider {
  const _FaceCheckCredentials(this._values);

  final Json _values;

  @override
  Future<AWSCredentials> resolve() async {
    final accessKeyId = _values['access_key_id'];
    final secretAccessKey = _values['secret_access_key'];
    final sessionToken = _values['session_token'];
    final expiresAt = _values['expires_at'];
    if (accessKeyId is! String ||
        secretAccessKey is! String ||
        sessionToken is! String ||
        expiresAt is! String) {
      throw const FormatException('Invalid face-check credentials.');
    }
    return TemporaryCredentials(
      accessKeyId,
      secretAccessKey,
      sessionToken,
      DateTime.parse(expiresAt),
    );
  }
}

/// [fullName] and [ghanaCardNo] are what the person already typed (never asked twice);
/// [onPhoto] gets the camera photo (it can be used as the selfie); [autoContinue] leaves
/// at once when the check is already done or with a person.
Future<bool> openFaceCheck(
  BuildContext context,
  String purpose, {
  ApiException? fromError,
  String? fullName,
  String? ghanaCardNo,
  ValueChanged<List<int>>? onPhoto,
  ValueChanged<String>? onGhanaCard,
  bool autoContinue = false,
}) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => FaceCheckScreen(
        purpose: purpose,
        initialError: fromError,
        fullName: fullName,
        ghanaCardNo: ghanaCardNo,
        onPhoto: onPhoto,
        onGhanaCard: onGhanaCard,
        autoContinue: autoContinue,
      ),
    ),
  );
  return result == true;
}

Future<bool> handleFaceCheckError(
  BuildContext context,
  ApiException error,
) async {
  if (error.status == 403 &&
      const {
        'FACE_CHECK_REQUIRED',
        'FACE_CHECK_IN_REVIEW',
        'FACE_CHECK_REFUSED',
      }.contains(error.code)) {
    final purpose = error.purpose ?? FaceCheckPurpose.work;
    if (error.code == 'FACE_CHECK_REQUIRED' ||
        error.code == 'FACE_CHECK_IN_REVIEW') {
      return openFaceCheck(context, purpose, fromError: error);
    }
    final refused = error.code == 'FACE_CHECK_REFUSED';
    await showDjSheet<void>(
      context,
      builder: (sheetContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              refused ? Symbols.error_rounded : Symbols.hourglass_top_rounded,
              size: 44,
              color: refused ? DJ.red : DJ.gold,
            ),
            const SizedBox(height: 12),
            Text(
              refused ? 'Face check refused' : 'Waiting for approval',
              textAlign: TextAlign.center,
              style: djDisplay(21, weight: 800),
            ),
            const SizedBox(height: 8),
            Text(
              error.message,
              textAlign: TextAlign.center,
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 18),
            DjButton('OK', onPressed: () => Navigator.pop(sheetContext)),
          ],
        ),
      ),
    );
  }
  return false;
}

class FaceCheckScreen extends StatefulWidget {
  const FaceCheckScreen({
    super.key,
    required this.purpose,
    this.initialError,
    this.capture,
    this.livenessLauncher,
    this.fullName,
    this.ghanaCardNo,
    this.onPhoto,
    this.onGhanaCard,
    this.autoContinue = false,
  });

  final String purpose;
  final ApiException? initialError;
  final String? fullName, ghanaCardNo;
  final ValueChanged<List<int>>? onPhoto;

  /// The Ghana Card number sent with the check (when the server asked for it), so the form can use it.
  final ValueChanged<String>? onGhanaCard;
  final bool autoContinue;
  /// Opens the camera (tests pass their own).
  final FaceCaptureLauncher? capture;
  final FaceLivenessLauncher? livenessLauncher;

  @override
  State<FaceCheckScreen> createState() => _FaceCheckScreenState();
}

class _FaceCheckScreenState extends State<FaceCheckScreen> {
  final _ghanaCard = TextEditingController();
  late final TextEditingController _fullName;
  bool _consent = false;
  bool _loading = true;
  bool _sending = false;
  bool _refreshingStatus = false;
  bool _attemptedStart = false;
  int _retryWaitSeconds = 0;
  Timer? _retryTimer;
  String? _pendingAmazonSubmissionKey;
  String? _error;
  bool _sessionClosed = false;
  Json _status = const {};

  @override
  void initState() {
    super.initState();
    _fullName = TextEditingController(
      text: (widget.fullName?.trim().isNotEmpty ?? false)
          ? widget.fullName!.trim()
          : context.read<AccountStore>().name.trim(),
    );
    final card = widget.ghanaCardNo?.trim().toUpperCase() ?? '';
    if (RegExp(r'^GHA-\d{9}-\d$').hasMatch(card)) _ghanaCard.text = card;
    unawaited(_load());
  }

  @override
  void dispose() {
    _ghanaCard.dispose();
    _fullName.dispose();
    _retryTimer?.cancel();
    super.dispose();
  }

  Json _unwrap(Json response) => response['data'] is Map
      ? Map<String, dynamic>.from(response['data'] as Map)
      : response;

  Future<void> _load() async {
    try {
      final response = await context.read<DjobsApi>().getFaceCheck();
      if (!mounted) return;
      setState(() {
        _status = _unwrap(response);
        _loading = false;
      });
      _leaveIfSettled();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.detailForUi;
        _loading = false;
      });
    }
  }

  /// Opened for the person (not by them): nothing to do here when it's done or with a person.
  void _leaveIfSettled() {
    if (!widget.autoContinue || !mounted) return;
    final st = _faceCheckState;
    final settled = st == 'passed' ||
        st == 'approved' ||
        ((st == 'review' || st == 'checking') &&
            widget.purpose == FaceCheckPurpose.registration);
    if (settled) Navigator.pop(context, true);
  }

  /// The server itself just asked for a check (e.g. 403 FACE_CHECK_REQUIRED on sending).
  bool get _demanded =>
      widget.initialError != null &&
      widget.initialError!.code != 'FACE_CHECK_IN_REVIEW' &&
      widget.initialError!.code != 'FACE_CHECK_REFUSED';

  bool get _ghanaCardNeeded => _status['ghana_card_needed'] == true;

  /// Already typed on the form before: don't ask again.
  bool get _cardGiven => _cardValid && (widget.ghanaCardNo?.isNotEmpty ?? false);
  bool get _nameGiven => widget.fullName?.trim().isNotEmpty ?? false;

  /// The person's standing comes from `state`; the last try's own status is only a fallback.
  String get _faceCheckState {
    final top = _status['state'];
    if (top is String && top.isNotEmpty) return top;
    final latest = _status['latest'];
    final latestState = latest is Map ? latest['state'] ?? latest['status'] : null;
    return latestState is String ? latestState : 'none';
  }

  bool get _faceCheckNotRequired {
    if (_demanded) return false;
    if (_status['required'] == false) return true;
    final neededFor = _status['needed_for'];
    return neededFor is Map && neededFor[widget.purpose] == false;
  }

  Map<String, dynamic>? get _latest => _status['latest'] is Map
      ? Map<String, dynamic>.from(_status['latest'] as Map)
      : null;

  /// The last picture couldn't be used (dark, blurred, no face…): it didn't use up a try.
  bool get _retake => _latest?['retake'] == true;

  bool get _cardValid =>
      RegExp(r'^GHA-\d{9}-\d$').hasMatch(_ghanaCard.text.trim().toUpperCase());

  void _startRetryCooldown() {
    _retryTimer?.cancel();
    setState(() => _retryWaitSeconds = 60);
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_retryWaitSeconds <= 1) {
        timer.cancel();
        setState(() => _retryWaitSeconds = 0);
      } else {
        setState(() => _retryWaitSeconds--);
      }
    });
  }

  Future<void> _refreshStatus() async {
    if (_refreshingStatus) return;
    setState(() => _refreshingStatus = true);
    try {
      final response = await context.read<DjobsApi>().getFaceCheck();
      if (!mounted) return;
      setState(() {
        _status = _unwrap(response);
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.detailForUi);
    } finally {
      if (mounted) setState(() => _refreshingStatus = false);
    }
  }

  /// Our own front camera: a selfie, then 3 to 5 frames while the head turns (API 0.70).
  Future<void> _captureCameraAndSubmit() async {
    final shot = await (widget.capture ?? openFaceCapture)(context);
    if (shot == null || !mounted) return;
    await _submit(
      key: ApiClient.newKey(),
      selfie: ApiFile('selfie', 'face-check.jpg', shot.selfie),
      frames: [
        for (final (i, f) in shot.frames.indexed)
          ApiFile('liveness[]', 'frame$i.jpg', f),
      ],
    );
    // Only a photo the check accepted (passed, or sent to a person) stands in for the
    // registration selfie; a refused try never does.
    const accepted = {'passed', 'approved', 'review', 'checking'};
    if (!mounted) return;
    if (accepted.contains(_faceCheckState) && !_retake) {
      FaceCheckPhoto.keep(shot.selfie);
      widget.onPhoto?.call(shot.selfie);
    } else {
      FaceCheckPhoto.clear();
    }
  }

  Future<void> _submit({
    required String key,
    ApiFile? selfie,
    List<ApiFile> frames = const [],
  }) async {
    final api = context.read<DjobsApi>();
    final account = context.read<AccountStore>();
    final serverName = account.user?['name'];
    final accountNameMissing =
        serverName is! String || serverName.trim().isEmpty;
    final response = await api.submitFaceCheck(
      purpose: widget.purpose,
      key: key,
      selfie: selfie,
      frames: frames,
      ghanaCardNo: selfie != null && _ghanaCardNeeded
          ? _ghanaCard.text.trim().toUpperCase()
          : null,
      fullName: selfie != null && accountNameMissing
          ? _fullName.text.trim()
          : null,
    );
    if (!mounted) return;
    setState(() {
      _status = _unwrap(response);
      _pendingAmazonSubmissionKey = null;
      _error = null;
    });
    if (selfie != null && _ghanaCardNeeded && _cardValid) {
      widget.onGhanaCard?.call(_ghanaCard.text.trim().toUpperCase());
    }
    // Rarely the answer isn't ready yet: ask again every few seconds.
    for (var i = 0; i < 10 && _faceCheckState == 'checking'; i++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      try {
        final next = _unwrap(await api.getFaceCheck());
        if (!mounted) return;
        setState(() => _status = next);
      } on ApiException {
        break;
      }
    }
    unawaited(_retake ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact());
  }

  Future<void> _launchAmazon({
    required String sessionId,
    required String region,
    required Json credentials,
  }) {
    return AmplifyFaceLiveness(
      credentialsProvider: _FaceCheckCredentials(credentials),
    ).start(sessionId: sessionId, region: region);
  }

  Future<void> _startFaceCheck() async {
    if (!_consent) return;
    if (_retryWaitSeconds > 0 && _pendingAmazonSubmissionKey == null) return;
    final account = context.read<AccountStore>();
    final serverName = account.user?['name'];
    final accountNameMissing =
        serverName is! String || serverName.trim().isEmpty;
    FocusScope.of(context).unfocus();
    setState(() => _attemptedStart = true);
    if (_ghanaCardNeeded && !_cardValid) {
      setState(
        () => _error =
            'Enter a valid Ghana Card number, for example GHA-123456789-0.',
      );
      return;
    }
    if (accountNameMissing && _fullName.text.trim().isEmpty) {
      setState(() => _error = 'Enter your full name to continue.');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final pendingSubmissionKey = _pendingAmazonSubmissionKey;
      if (pendingSubmissionKey != null) {
        await _submit(key: pendingSubmissionKey);
        return;
      }

      final session = _unwrap(
        await context.read<DjobsApi>().createFaceCheckSession(
          purpose: widget.purpose,
          key: ApiClient.newKey(),
          ghanaCardNo: _ghanaCardNeeded
              ? _ghanaCard.text.trim().toUpperCase()
              : null,
          fullName: accountNameMissing ? _fullName.text.trim() : null,
        ),
      );
      final provider = session['provider'];
      if (provider == 'camera') {
        await _captureCameraAndSubmit();
        return;
      }
      if (provider != 'amazon') {
        throw const FormatException(
          'The face-check provider is not supported.',
        );
      }

      final sessionId = session['session_id'];
      final region = session['region'];
      final rawCredentials = session['credentials'];
      if (sessionId is! String ||
          sessionId.isEmpty ||
          region is! String ||
          region.isEmpty ||
          rawCredentials is! Map) {
        throw const FormatException('The face-check session is incomplete.');
      }
      final credentials = Map<String, dynamic>.from(rawCredentials);
      try {
        await (widget.livenessLauncher ?? _launchAmazon)(
          sessionId: sessionId,
          region: region,
          credentials: credentials,
        );
      } on FaceLivenessException catch (e) {
        if (!mounted) return;
        setState(
          () => _error = switch (e.code) {
            FaceLivenessErrorCode.userCancelled => 'Face check cancelled. You can start again whenever you’re ready.',
            FaceLivenessErrorCode.cameraPermissionDenied => 'Allow camera access for D-JOBS in your phone settings, then try again.',
            _ => 'The face check could not finish. Please start a new check.',
          },
        );
        return;
      }

      final key = ApiClient.newKey();
      setState(() => _pendingAmazonSubmissionKey = key);
      await _submit(key: key);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 429 ||
          (e.status == 503 && _pendingAmazonSubmissionKey == null)) {
        _startRetryCooldown();
      }
      if ((e.status == 409 && _pendingAmazonSubmissionKey == null) ||
          e.status == 403) {
        _pendingAmazonSubmissionKey = null;
        await _refreshStatus();
        if (!mounted) return;
        final refreshedState = _faceCheckState;
        final hasResult = const {
          'passed',
          'approved',
          'review',
          'checking',
          'rejected',
          'failed',
        }.contains(refreshedState);
        if (e.status == 409 && !hasResult) {
          setState(() => _sessionClosed = true);
        } else if (!_faceCheckNotRequired && !hasResult) {
          setState(() => _error = e.detailForUi);
        }
      } else {
        if (e.status != 503 && !e.offline) {
          _pendingAmazonSubmissionKey = null;
        }
        setState(() {
          _error = e.status == 429
              ? 'Too many tries. Please wait a minute and try again.'
              : e.status == 503
              ? _pendingAmazonSubmissionKey == null
                    ? 'The face-check service is unavailable. Please try again in a minute.'
                    : 'The result could not be sent. Retry to send the same result again.'
              : e.status == 409
              ? 'That face-check session expired. Start a new check.'
              : e.fields['selfie']?.firstOrNull ??
                    e.fields['ghana_card_no']?.firstOrNull ??
                    e.fields['full_name']?.firstOrNull ??
                    e.detailForUi;
        });
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.code.contains('permission')
            ? 'Allow camera access for D-JOBS in your phone settings, then try again.'
            : 'Could not open the camera. Please try again.',
      );
    } on FileSystemException {
      if (mounted) {
        setState(
          () => _error = 'Could not read the camera image. Please try again.',
        );
      }
    } on FormatException catch (e) {
      if (mounted) {
        setState(
          () =>
              _error = e.message == 'The camera image must be 5 MB or smaller.'
              ? e.message
              : 'The face-check session could not be started. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _problemTitle(Object? problem) => switch (problem) {
    'no_face' => 'We couldn’t see your face',
    'too_dark' => 'The picture is too dark',
    'too_bright' => 'The picture is too bright',
    'blurry' => 'The picture is blurred',
    'too_small' => 'Come a little closer',
    'cut_off' => 'Your face is cut off',
    'many_faces' => 'Only you in the picture',
    'moved_away' => 'Stay in front of the camera',
    _ => 'Let’s take that again',
  };

  static IconData _problemIcon(Object? problem) => switch (problem) {
    'too_dark' => Symbols.dark_mode_rounded,
    'too_bright' => Symbols.light_mode_rounded,
    'blurry' => Symbols.blur_on_rounded,
    'too_small' => Symbols.zoom_in_rounded,
    'cut_off' => Symbols.crop_free_rounded,
    'many_faces' => Symbols.group_rounded,
    'moved_away' => Symbols.directions_walk_rounded,
    _ => Symbols.face_rounded,
  };

  String _purposeTitle() => switch (widget.purpose) {
    FaceCheckPurpose.registration => 'Verify your registration',
    FaceCheckPurpose.booking => 'Verify before booking',
    FaceCheckPurpose.work => 'Verify before taking work',
    FaceCheckPurpose.payout => 'Verify for payout changes',
    _ => 'Verify your face',
  };

  @override
  Widget build(BuildContext context) {
    final state = _faceCheckState;
    final latest = _status['latest'] is Map
        ? Map<String, dynamic>.from(_status['latest'] as Map)
        : null;
    final latestMessage = latest?['message'] as String?;
    final review = state == 'review' || state == 'checking';
    final passed = state == 'passed' || state == 'approved';
    final notRequired = _faceCheckNotRequired || _sessionClosed;
    // A picture that couldn't be used: show its message and take another, no "tries left".
    final retake = _retake && !review && !passed;
    final triesLeft = retake ? null : (_status['tries_left'] as num?)?.toInt();
    final rejected = state == 'rejected' && !_demanded && !retake;
    final askedAgain = state == 'asked';
    final canRetryFailed =
        retake || (state == 'failed' && (triesLeft == null || triesLeft > 0));
    final noTriesLeft = state == 'failed' && triesLeft == 0 && !retake;
    final registrationReview =
        review && widget.purpose == FaceCheckPurpose.registration;
    final canContinue = passed || notRequired || registrationReview;
    final canStart =
        !passed && !notRequired && !review && !rejected && !noTriesLeft;
    final heroTitle = askedAgain ? 'A new face check is needed' : _purposeTitle();
    final accountStore = context.watch<AccountStore>();
    final serverName = accountStore.user?['name'];
    final accountNameMissing =
        serverName is! String || serverName.trim().isEmpty;
    final hero = _sending
        ? _Hero(
            icon: Symbols.face_retouching_natural_rounded,
            color: DJ.teal,
            title: 'Checking…',
            subtitle: 'Keep this screen open until you see a result.',
          )
        : passed
        ? _Hero(
            icon: Symbols.verified_user_rounded,
            color: DJ.teal,
            title: 'Face check passed',
            subtitle: 'You can continue.',
            pop: true,
          )
        : review
        ? _Hero(
            icon: Symbols.hourglass_top_rounded,
            color: DJ.gold,
            title: state == 'checking'
                ? 'Checking your face…'
                : 'Waiting for approval',
            subtitle: state == 'checking'
                ? 'This takes a few seconds.'
                : 'We’ll send you an SMS when it’s done.',
          )
        : retake && !notRequired
        ? _Hero(
            icon: _problemIcon(latest?['problem']),
            color: DJ.gold,
            title: _problemTitle(latest?['problem']),
            subtitle: 'This picture didn’t count. Take another one.',
          )
        : rejected && !notRequired
        ? _Hero(
            icon: Symbols.block_rounded,
            color: DJ.red,
            title: 'Face check refused',
            subtitle: 'You cannot send another check here.',
          )
        : noTriesLeft && !notRequired
        ? _Hero(
            icon: Symbols.block_rounded,
            color: DJ.red,
            title: 'No tries left',
            subtitle: 'Contact support if you think this is a mistake.',
          )
        : notRequired
        ? _Hero(
            icon: Symbols.task_alt_rounded,
            color: DJ.teal,
            title: 'Face check optional',
            subtitle: 'Nothing more to do right now.',
          )
        : _Hero(
            icon: Symbols.face_rounded,
            color: DJ.cream,
            title: heroTitle,
            subtitle: 'Takes about 10 seconds. Just your face and good light.',
          );

    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                children: [
                  TopBar(
                    title: 'Face check',
                    onBack: _sending
                        ? null
                        : () => Navigator.pop(context, false),
                  ),
                  Expanded(
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      children: [
                        Reveal(child: hero),
                        const SizedBox(height: 14),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.all(28),
                            child: Center(
                              child: CircularProgressIndicator(
                                semanticsLabel: 'Loading',
                              ),
                            ),
                          )
                        else if (passed)
                          Reveal(
                            index: 1,
                            child: _StatusCard(
                              color: DJ.teal,
                              icon: Symbols.check_circle_rounded,
                              label: 'Verified',
                              message: latestMessage ?? 'Your face check is complete. You can continue.',
                            ),
                          )
                        else if (review)
                          Reveal(
                            index: 1,
                            child: _StatusCard(
                              color: DJ.gold,
                              icon: Symbols.sms_rounded,
                              label: state == 'checking'
                                  ? 'Checking'
                                  : 'Sent',
                              message: state == 'checking'
                                  ? 'Please keep this screen open.'
                                  : 'Your face check was sent. You don’t need to do anything now.',
                              note: registrationReview
                                  ? 'You can continue your registration.'
                                  : null,
                            ),
                          )
                        else if (notRequired)
                          Reveal(
                            index: 1,
                            child: _StatusCard(
                              color: DJ.teal,
                              icon: Symbols.check_circle_rounded,
                              label: 'No check needed',
                              message: _sessionClosed
                                  ? 'Your face check is already done, or not needed right now. You can continue.'
                                  : 'A face check is not required for this action right now. You can continue without one.',
                            ),
                          )
                        else if ((rejected || noTriesLeft) && !notRequired)
                          Reveal(
                            index: 1,
                            child: _StatusCard(
                              color: DJ.red,
                              icon: Symbols.error_rounded,
                              label: 'Reason',
                              message:
                                  latestMessage ??
                                  (_status['message'] as String?) ??
                                  'The face check was refused.',
                            ),
                          )
                        else ...[
                          if ((canRetryFailed || askedAgain) && latestMessage != null) ...[
                            Reveal(
                              index: 1,
                              child: _StatusCard(
                                key: ValueKey('last-$latestMessage'),
                                color: DJ.gold,
                                icon: retake ? _problemIcon(latest?['problem']) : Symbols.refresh_rounded,
                                label: retake ? 'What to fix' : askedAgain ? 'Why again' : 'Last result',
                                message: latestMessage,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (!(retake && _consent)) Reveal(index: 1, child: const _Steps()),
                          if ((accountNameMissing && !_nameGiven) || (_ghanaCardNeeded && !_cardGiven)) ...[
                            const SizedBox(height: 12),
                            Reveal(
                              index: 2,
                              child: DjCard(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Symbols.badge_rounded,
                                          size: 20,
                                          color: DJ.teal,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Your details',
                                          style: dj(14.5, weight: 750),
                                        ),
                                      ],
                                    ),
                                    if (accountNameMissing && !_nameGiven)
                                      DjField(
                                        label: 'Full name',
                                        helper: 'Enter the name on your account documents.',
                                        child: DjInput(
                                          controller: _fullName,
                                          hint: 'First and last name',
                                          prefixIcon: Symbols.person_rounded,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          error:
                                              _attemptedStart &&
                                                  _fullName.text.trim().isEmpty
                                              ? 'Enter your full name'
                                              : null,
                                          onChanged: (_) => setState(() {}),
                                        ),
                                      ),
                                    if (_ghanaCardNeeded && !_cardGiven)
                                      DjField(
                                        label: 'Ghana Card number',
                                        helper: 'Only needed when requested for this check.',
                                        child: DjInput(
                                          controller: _ghanaCard,
                                          keyboardType: TextInputType.text,
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          inputFormatters: [
                                            FilteringTextInputFormatter.allow(
                                              RegExp(r'[A-Za-z0-9-]'),
                                            ),
                                            LengthLimitingTextInputFormatter(
                                              15,
                                            ),
                                          ],
                                          hint: 'GHA-123456789-0',
                                          error: _attemptedStart && !_cardValid
                                              ? 'Enter a valid Ghana Card number'
                                              : null,
                                          onChanged: (_) => setState(() {}),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (!(retake && _consent)) ...[
                          const SizedBox(height: 12),
                          Reveal(
                            index: 3,
                            child: DjCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Material(
                                type: MaterialType.transparency,
                                child: CheckboxListTile(
                                  value: _consent,
                                  activeColor: DJ.teal,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  onChanged: _sending
                                      ? null
                                      : (value) => setState(
                                          () => _consent = value == true,
                                        ),
                                  title: Text(
                                    'I agree to a live face check with my front camera. Gallery photos are never used.',
                                    style: dj(12.5, height: 1.4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          ],
                          if (triesLeft != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              '$triesLeft try${triesLeft == 1 ? '' : 's'} left',
                              textAlign: TextAlign.center,
                              style: dj(12.5, color: DJ.mute),
                            ),
                          ],
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Semantics(
                            liveRegion: true,
                            child: ErrorBanner(_error!),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!_loading && canContinue)
                    FooterBar(
                      child: DjButton(
                        'Continue',
                        onPressed: _sending
                            ? null
                            : () => Navigator.pop(context, true),
                      ),
                    )
                  else if (!_loading && canStart)
                    FooterBar(
                      child: DjButton(
                        _pendingAmazonSubmissionKey != null
                            ? 'Send result again'
                            : _retryWaitSeconds > 0
                            ? 'Try again in ${_retryWaitSeconds ~/ 60}:${(_retryWaitSeconds % 60).toString().padLeft(2, '0')}'
                            : canRetryFailed
                            ? 'Try again'
                            : 'Start face check',
                        icon: _pendingAmazonSubmissionKey != null
                            ? Symbols.refresh_rounded
                            : retake
                            ? Symbols.photo_camera_rounded
                            : Symbols.face_rounded,
                        loading: _sending,
                        onPressed:
                            _consent &&
                                !_sending &&
                                (_retryWaitSeconds == 0 ||
                                    _pendingAmazonSubmissionKey != null)
                            ? _startFaceCheck
                            : null,
                      ),
                    )
                  else if (!_loading && review)
                    FooterBar(
                      child: DjButton(
                        'Refresh status',
                        icon: Symbols.refresh_rounded,
                        loading: _refreshingStatus,
                        onPressed: _refreshingStatus ? null : _refreshStatus,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.pop = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool pop;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final mark = TweenAnimationBuilder<double>(
      key: ValueKey(title),
      tween: Tween(begin: pop && !still ? .6 : 1, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: .14),
          border: Border.all(color: color, width: 2),
        ),
        child: Icon(icon, size: 30, color: color, fill: 1),
      ),
    );
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: djDisplay(19, weight: 800, color: DJ.cream)),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: dj(13, color: DJ.cream.withValues(alpha: .82), height: 1.4),
        ),
      ],
    );

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [DJ.brandNavy, DJ.ink],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: color.withValues(alpha: .35)),
        ),
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 260),
          child: LayoutBuilder(
            key: ValueKey(title),
            builder: (context, box) {
              final stacked =
                  box.maxWidth < 260 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20;
              return stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [mark, const SizedBox(height: 12), copy],
                    )
                  : Row(
                      children: [
                        mark,
                        const SizedBox(width: 14),
                        Expanded(child: copy),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    super.key,
    required this.color,
    required this.icon,
    required this.label,
    required this.message,
    this.note,
  });

  final Color color;
  final IconData icon;
  final String label;
  final String message;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final labelColor = color == DJ.gold ? DJ.goldInk : color;
    return Semantics(
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: .45)),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 5,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(18),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 18, color: labelColor, fill: 1),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              label,
                              style: dj(12.5, weight: 800, color: labelColor),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(message, style: dj(14, height: 1.45)),
                      if (note != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          note!,
                          style: dj(
                            13,
                            color: DJ.mute,
                            weight: 650,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Steps extends StatefulWidget {
  const _Steps();

  @override
  State<_Steps> createState() => _StepsState();
}

class _StepsState extends State<_Steps> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const steps = [
      (Symbols.center_focus_strong_rounded, 'Put your face in the oval and hold still'),
      (Symbols.sync_alt_rounded, 'Slowly turn your head left and right'),
      (Symbols.verified_user_rounded, 'See your result right away'),
    ];
    final oval = AnimatedBuilder(
      animation: _pulse,
      builder: (_, child) {
        final t = Curves.easeInOut.transform(_pulse.value);
        return Container(
          width: 112,
          height: 140,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(Radius.elliptical(56, 70)),
            border: Border.all(color: DJ.gold, width: 3),
            boxShadow: [
              BoxShadow(
                color: DJ.gold.withValues(alpha: .10 + .18 * t),
                blurRadius: 10 + 14 * t,
                spreadRadius: 1 + 4 * t,
              ),
            ],
          ),
          child: child,
        );
      },
      child: Icon(
        Symbols.face_rounded,
        size: 64,
        color: DJ.teal.withValues(alpha: .85),
      ),
    );

    return DjCard(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: oval),
          const SizedBox(height: 18),
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DJ.teal.withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: dj(13, weight: 800, color: DJ.teal),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(steps[i].$2, style: dj(14, weight: 650)),
                ),
                Icon(steps[i].$1, size: 20, color: DJ.mute),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: DJ.gold.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Symbols.lightbulb_rounded, size: 18, color: DJ.goldInk),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Good light on your face, no cap or sunglasses. Only the live camera is used, never your gallery.',
                    style: dj(12, color: DJ.goldInk, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
