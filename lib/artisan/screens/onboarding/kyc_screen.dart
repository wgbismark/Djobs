import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/artisan_registration.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/ghana_phone.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';

class KycScreen extends StatefulWidget {
  const KycScreen({super.key, this.resubmission = false});
  final bool resubmission;

  @override
  State<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends State<KycScreen> {
  final _picker = ImagePicker();
  late final TextEditingController _name, _card, _momo;
  final List<_UploadedDocument> _documents = [];
  final Set<String> _uploading = {};
  final Map<String, String> _uploadKeys = {};
  String? _network;
  String? _error, _submissionKey;
  bool _busy = false;

  /// Where the artisan is based: from GPS or pinned on the map. Kept on the phone and sent on submit.
  LatLng? _spot;
  String? _spotLabel;
  bool _locating = false;

  /// The partner manager D-JOBS assigns for this spot (read-only); null = none yet.
  Json? _manager;
  bool _managerLoading = false, _managerChecked = false;
  List<Json> _others = const [];
  static const _spotKey = 'artisan_signup_spot';

  /// "You are a partner manager" is shown once per account in this app session.
  static final _pmNoticeShown = <String>{};

  /// Tapped a face check or document before choosing where they are based.
  bool _spotFirst = false;

  /// Tapped Continue with something missing: mark each missing field in red.
  bool _tried = false;
  final _cardField = GlobalKey();
  final _momoField = GlobalKey();
  final _spotField = GlobalKey();
  final _faceField = GlobalKey();
  final _proofField = GlobalKey();
  bool get _showMissing => _tried && !widget.resubmission;
  bool get _momoNumberOk => GhanaPhone.valid(_momo.text);
  bool get _selfieOk =>
      _documents.any((d) => d.kind == 'selfie') ||
      (_faceDone && !_selfieNeeded);
  bool get _proofOk =>
      _count('certificate') > 0 || _count('proof_of_work') >= 2;

  /// Continue: send when everything is there, else show (and scroll to) what's missing.
  void _continue() {
    if (_missingRequirements.isEmpty) {
      _submit();
      return;
    }
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _tried = true);
    final first = widget.resubmission
        ? null
        : !_cardOk
        ? _cardField
        : _network == null || !_momoNumberOk
        ? _momoField
        : _spot == null
        ? _spotField
        : !_selfieOk
        ? _faceField
        : !_proofOk
        ? _proofField
        : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = first?.currentContext;
      if (!mounted || c == null) return;
      Scrollable.ensureVisible(
        c,
        alignment: .15,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Widget _missingNote(String text) => Padding(
    padding: const EdgeInsets.only(top: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Symbols.error_rounded, size: 16, color: DJ.red, fill: 1),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: dj(12.5, color: DJ.red, weight: 650, height: 1.35),
          ),
        ),
      ],
    ),
  );

  static final _cardRe = RegExp(r'^GHA-\d{9}-\d$');
  bool get _cardOk => _cardRe.hasMatch(_card.text.trim().toUpperCase());
  int _count(String kind) =>
      _documents.where((document) => document.kind == kind).length;
  List<String> get _missingRequirements {
    final me = context.read<SessionStore>().me;
    if (me == null) return ['Account details are still loading'];
    return artisanRegistrationMissingRequirements(
      resubmission: widget.resubmission,
      fullNameValid:
          _name.text
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.length >= 2)
              .length >=
          2,
      ghanaCardValid: _cardOk,
      hasLocation: _spot != null,
      hasMobileMoneyNetwork: _network != null,
      validMobileMoneyNumber: GhanaPhone.valid(_momo.text),
      hasRegionOrDistrict:
          me.districtCode.isNotEmpty || me.regionCode.isNotEmpty,
      hasTrade: me.tradeCode.isNotEmpty,
      acceptedTerms: me.termsVersion.isNotEmpty,
      hasSelfie:
          _documents.any((document) => document.kind == 'selfie') ||
          (_faceDone && !_selfieNeeded),
      workPhotoCount: _count('proof_of_work'),
      hasCertificate: _count('certificate') > 0,
      resubmittedDocumentCount: _documents.length,
    );
  }

  bool get _canSubmit =>
      !_busy && _uploading.isEmpty && _missingRequirements.isEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final photo = FaceCheckPhoto.recent;
      if (mounted && photo != null) _useFacePhoto(photo);
    });
    final me = context.read<SessionStore>().me!;
    _name = TextEditingController(text: me.name);
    _card = TextEditingController(
      text: GhanaCardFormatter.format(me.ghanaCard),
    );
    _momo = TextEditingController(text: GhanaPhone.format(me.phone));
    // A spot chosen earlier (e.g. before going back to step 1) is kept.
    const FlutterSecureStorage().read(key: _spotKey).then((v) {
      final p = v?.split('|');
      if (!mounted || p == null || p.length < 2) return;
      final lat = double.tryParse(p[0]), lng = double.tryParse(p[1]);
      if (lat == null || lng == null) return;
      setState(() {
        _spot = LatLng(lat, lng);
        _spotLabel = p.length > 2 && p[2].isNotEmpty ? p[2] : null;
      });
      _findManager(LatLng(lat, lng));
    }, onError: (Object _) {});
    if (!widget.resubmission) unawaited(_loadFaceState());
  }

  /// A face check already passed (or with a person) counts: nobody does it twice.
  Future<void> _loadFaceState() async {
    try {
      final r = await context.read<DjobsApi>().getFaceCheck();
      final d = r['data'] is Map ? r['data'] as Map : r;
      final latest = d['latest'] is Map ? d['latest'] as Map : const {};
      final st = d['state'] ?? latest['state'];
      final needed = d['needed_for'];
      final stillNeeded = needed is Map && needed['registration'] == true;
      if (!mounted || stillNeeded || latest['retake'] == true) return;
      if (const {'passed', 'approved', 'review'}.contains(st)) {
        setState(() => _faceDone = true);
      }
    } on ApiException {
      // Unknown: the face card stays, and sending asks for it if needed.
    } catch (_) {}
  }

  /// Uploads come after the partner manager step: ask for the location first.
  bool _needSpotFirst() {
    if (widget.resubmission || _spot != null) return false;
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _spotFirst = true);
    final c = _spotField.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(
        c,
        alignment: .15,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
    return true;
  }

  Future<void> _keepSpot(LatLng at, String? label) async {
    setState(() {
      _spot = at;
      _spotLabel = label;
      _error = null;
    });
    await const FlutterSecureStorage()
        .write(
          key: _spotKey,
          value: '${at.latitude}|${at.longitude}|${label ?? ''}',
        )
        .catchError((Object _) {});
    _findManager(at);
  }

  Future<void> _findManager(LatLng at) async {
    setState(() => _managerLoading = true);
    final district = context.read<SessionStore>().me?.districtCode;
    try {
      final r = await context.read<DjobsApi>().closestPartnerManager(
        at.latitude,
        at.longitude,
        district: district,
      );
      if (!mounted) return;
      // A moved pin or another district while this was loading: that answer wins.
      if (_spot != at) return;
      setState(() {
        _manager = r['data'] is Map
            ? Map<String, dynamic>.from(r['data'] as Map)
            : null;
        _others = [
          for (final o
              in (r['others'] is List ? r['others'] as List : const []))
            if (o is Map) Map<String, dynamic>.from(o),
        ].take(2).toList();
        _managerChecked = true;
        _managerLoading = false;
      });
      final pm =
          r['you_are_a_partner_manager'] ??
          (r['data'] is Map
              ? (r['data'] as Map)['you_are_a_partner_manager']
              : null);
      if (pm is Map) await _partnerManagerNotice(Map<String, dynamic>.from(pm));
    } on ApiException {
      // not on this server yet: say nothing
    } catch (_) {
      // an odd answer: the card says "Not assigned yet"
    } finally {
      if (mounted) setState(() => _managerLoading = false);
    }
  }

  /// The number signed in belongs to a partner manager: nobody approves themselves.
  /// Continue carries on (the next partner manager gets it); Cancel goes home, nothing sent.
  Future<void> _partnerManagerNotice(Json pm) async {
    final id = context.read<SessionStore>().me?.id ?? '';
    if (_pmNoticeShown.contains(id) || !mounted) return;
    _pmNoticeShown.add(id);
    String text(Object? v) => v is String ? v.trim() : '';
    final title = text(pm['title']).isEmpty
        ? 'You are a partner manager'
        : text(pm['title']);
    final message = text(pm['message']);
    final go = await showDjSheet<bool>(
      context,
      builder: (sheet) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: PopIn(
                child: IconTile(
                  Symbols.badge_rounded,
                  size: 58,
                  bg: DJ.goldSoft,
                  fg: DJ.goldDeep,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: djDisplay(21, weight: 800),
            ),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: dj(14, color: DJ.mute, height: 1.45),
              ),
            ],
            const SizedBox(height: 18),
            DjButton(
              'Continue',
              icon: Symbols.arrow_forward_rounded,
              onPressed: () => Navigator.pop(sheet, true),
            ),
            const SizedBox(height: 8),
            DjButton(
              'Cancel',
              variant: BtnVariant.secondary,
              onPressed: () => Navigator.pop(sheet, false),
            ),
          ],
        ),
      ),
    );
    if (go == false && mounted) context.read<RoleStore>().clear();
  }

  Widget _managerCard() {
    final m = _manager;
    String text(Object? v) {
      final t = v is Map ? '${v['name'] ?? ''}' : '${v ?? ''}';
      return t == 'null' ? '' : t.trim();
    }

    String distance(Object? metres) {
      if (metres is! num) return '';
      return metres < 1000
          ? '${metres.round()} m away'
          : '${(metres / 1000).toStringAsFixed(metres < 10000 ? 1 : 0)} km away';
    }

    final office = m?['office'] is Map ? m!['office'] as Map : const {};
    final business = text(m?['business_name']);
    final person = text(m?['name']);
    final title = business.isNotEmpty
        ? business
        : (person.isNotEmpty ? person : 'Assigned');
    Widget line(IconData icon, String value) => value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 16, color: DJ.mute),
                const SizedBox(width: 8),
                Expanded(child: Text(value, style: dj(13, height: 1.35))),
              ],
            ),
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AnimatedSize(
        duration: Duration(milliseconds: calm(context) ? 0 : 260),
        alignment: Alignment.topCenter,
        child: DjCard(
          padding: const EdgeInsets.all(14),
          border: m == null ? null : DJ.teal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: DJ.accentSoft,
                      shape: BoxShape.circle,
                    ),
                    child: _managerLoading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Symbols.support_agent_rounded,
                            color: DJ.accent,
                            fill: 1,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your partner manager',
                          style: dj(12, color: DJ.mute, weight: 650),
                        ),
                        Text(
                          _managerLoading
                              ? 'Finding the one near you…'
                              : (m == null ? 'Not assigned yet' : title),
                          style: dj(15.5, weight: 800),
                        ),
                        if (m != null &&
                            business.isNotEmpty &&
                            person.isNotEmpty)
                          Text(
                            person,
                            style: dj(13, color: DJ.mute, weight: 650),
                          ),
                      ],
                    ),
                  ),
                  if (m != null && !_managerLoading)
                    Icon(Symbols.verified_rounded, color: DJ.teal, fill: 1),
                ],
              ),
              if (m != null && !_managerLoading) ...[
                const SizedBox(height: 4),
                line(Symbols.location_city_rounded, text(m['district'])),
                line(Symbols.storefront_rounded, text(office['address'])),
                line(Symbols.schedule_rounded, text(office['hours'])),
                line(Symbols.call_rounded, text(office['phone'])),
                line(Symbols.near_me_rounded, distance(m['distance_m'])),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: DJ.tealSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  m == null
                      ? 'D-JOBS assigns the partner manager of your district (the closest office if your district has none yet). They approve your account.'
                      : 'The partner manager of your district (or the closest office if your district has none). They approve your account and you can see them later in your profile.',
                  style: dj(12.5, color: DJ.teal, weight: 650, height: 1.35),
                ),
              ),
              if (m != null && _others.isNotEmpty && !_managerLoading) ...[
                const SizedBox(height: 10),
                Text(
                  'Also near you',
                  style: dj(12, color: DJ.mute, weight: 700),
                ),
                for (final o in _others)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      [
                        text(o['business_name']).isNotEmpty
                            ? text(o['business_name'])
                            : text(o['name']),
                        text(o['district']),
                        distance(o['distance_m']),
                      ].where((x) => x.isNotEmpty).join(' · '),
                      style: dj(12.5, color: DJ.mute),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// GPS; if location can't be used (refused, off, Dual App), offers the map instead of failing.
  Future<void> _useHere() async {
    setState(() => _locating = true);
    final at = await _locate();
    if (!mounted) return;
    if (at == null) {
      setState(() => _locating = false);
      return;
    }
    final s = await Geo.reverse(at).catchError((Object _) => null);
    if (!mounted) return;
    setState(() => _locating = false);
    await _keepSpot(
      at,
      s == null ? null : [s.line, s.area].where((x) => x.isNotEmpty).join(', '),
    );
  }

  Widget _spotCard() {
    final at = _spot;
    final missing = (_showMissing || _spotFirst) && at == null;
    return DjField(
      key: _spotField,
      label: 'Where are you based?',
      helper: missing
          ? null
          : 'We use this to send you jobs nearby. Customers don’t see it.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjCard(
            padding: const EdgeInsets.all(12),
            border: missing ? DJ.red : null,
            borderWidth: missing ? 2 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (at != null) ...[
                  SpotMap(
                    key: ValueKey(at),
                    at: at,
                    height: 130,
                    title: _spotLabel ?? 'Your base',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Symbols.check_circle_rounded,
                        size: 18,
                        fill: 1,
                        color: DJ.green,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _spotLabel ?? 'Location saved',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: dj(13.5, weight: 650),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                DjButton(
                  _locating
                      ? 'Finding you…'
                      : (at == null
                            ? 'Use my current location'
                            : 'Update my location'),
                  loading: _locating,
                  height: 46,
                  variant: at == null
                      ? BtnVariant.primary
                      : BtnVariant.secondary,
                  icon: Symbols.my_location_rounded,
                  onPressed: _locating || _busy ? null : _useHere,
                ),
              ],
            ),
          ),
          if (missing)
            _missingNote(
              _spotFirst && !_showMissing
                  ? 'First tap “Use my current location”. Then add your face check and photos.'
                  : 'Tap “Use my current location” so we can send you jobs nearby.',
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _card.dispose();
    _momo.dispose();
    super.dispose();
  }

  Future<ImageSource?> _chooseSource(String kind) {
    if (kind == 'selfie') return Future.value(ImageSource.camera);
    return showDjSheet<ImageSource>(
      context,
      builder: (ctx) => Column(
        children: [
          Text('Add a document photo', style: dj(20, weight: 800)),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Symbols.photo_camera_rounded),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Symbols.photo_library_rounded),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    );
  }

  String _apiMessage(ApiException error) =>
      error.fields.values.expand((messages) => messages).firstOrNull ??
      error.message;

  void _keepDocument(String kind, Json response, [Uint8List? bytes]) {
    final uploaded = response['document'];
    if (uploaded is! Map ||
        uploaded['id'] is! String ||
        (uploaded['id'] as String).isEmpty) {
      throw const FormatException(
        'The server did not return the uploaded document ID.',
      );
    }
    if (!mounted) return;
    setState(() {
      if (kind != 'proof_of_work') {
        _documents.removeWhere((document) => document.kind == kind);
      }
      _documents.add(_UploadedDocument(kind, uploaded['id'] as String, bytes));
      _error = null;
    });
  }

  /// The face check's camera photo, sent as the selfie so nobody takes two.
  Future<void> _useFacePhoto(List<int> bytes) async {
    if (_documents.any((d) => d.kind == 'selfie')) return;
    final api = context.read<DjobsApi>();
    setState(() => _uploading.add('selfie'));
    try {
      final r = await api.uploadKycDocument(
        'selfie',
        ApiFile('file', 'face-check.jpg', Uint8List.fromList(bytes)),
        key: ApiClient.newKey(),
      );
      _keepDocument('selfie', r, Uint8List.fromList(bytes));
    } on ApiException {
      // Not fatal: the face check itself went through.
    } on FormatException {
      // Same.
    } finally {
      if (mounted) setState(() => _uploading.remove('selfie'));
    }
  }

  Future<void> _addDocument(String kind) async {
    if (_uploading.contains(kind) ||
        (kind == 'proof_of_work' && _count(kind) >= 3)) {
      return;
    }
    if (_needSpotFirst() || _managerLoading) return;
    final api = context.read<DjobsApi>();
    final source = await _chooseSource(kind);
    if (source == null || !mounted) return;
    String? actionKey;

    try {
      final photo = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
        preferredCameraDevice: kind == 'selfie'
            ? CameraDevice.front
            : CameraDevice.rear,
      );
      if (photo == null) return;
      if (!mounted) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 5 * 1024 * 1024) {
        setState(
          () => _error = 'Each photo must be 5 MB or smaller. Please choose or capture a smaller image.',
        );
        return;
      }
      // See it first: a blurry or wrong picture is taken again before anything is sent.
      final choice = await previewPhoto(
        context,
        bytes,
        title: switch (kind) {
          'selfie' => 'Use this selfie?',
          'certificate' => 'Use this certificate photo?',
          _ => 'Use this work photo?',
        },
        hint: kind == 'certificate'
            ? 'Make sure your name and the writing are clear.'
            : kind == 'selfie'
            ? 'Your whole face, in good light, nothing covering it.'
            : 'Show the work clearly, in good light.',
        again: source == ImageSource.camera ? 'Take another' : 'Choose another',
      );
      if (!mounted) return;
      if (choice != PhotoChoice.use) {
        if (choice == PhotoChoice.again) unawaited(_addDocument(kind));
        return;
      }

      setState(() {
        _uploading.add(kind);
        _error = null;
      });
      actionKey = '$kind:${photo.path}';
      final key = _uploadKeys.putIfAbsent(actionKey, ApiClient.newKey);
      final response = await api.uploadKycDocument(
        kind,
        ApiFile('file', photo.name, bytes),
        key: key,
      );
      _keepDocument(kind, response, bytes);
      _uploadKeys.remove(actionKey);

      HapticFeedback.lightImpact();
      return;
    } on ApiException catch (e) {
      if (e.status >= 400 && e.status < 500 && actionKey != null) {
        _uploadKeys.remove(actionKey);
      }
      if (mounted) {
        setState(() => _error = _apiMessage(e));
      }
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(
          () => _error =
              e.message ?? 'Could not open the camera or photo gallery.',
        );
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not read the selected photo: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _uploading.remove(kind));
      }
    }
  }

  Widget _documentCard(
    String kind,
    IconData icon,
    String title,
    String subtitle, {
    bool multiple = false,
  }) {
    final count = _count(kind);
    final done = multiple ? count >= 2 : count > 0;
    final busy = _uploading.contains(kind);
    final missing =
        _showMissing &&
        !done &&
        switch (kind) {
          'selfie' => !_selfieOk,
          'proof_of_work' || 'certificate' => !_proofOk,
          _ => false,
        };
    final detail = switch (kind) {
      'proof_of_work' => '$count of 2 required · up to 3 photos',
      'certificate' =>
        count > 0
            ? 'Uploaded · can replace'
            : 'Alternative to 2 work photos · photo of certificate',
      _ => count > 0 ? 'Uploaded · tap to replace' : subtitle,
    };
    return Padding(
      key: kind == 'proof_of_work' ? _proofField : null,
      padding: const EdgeInsets.only(bottom: 10),
      child: DjCard(
        onTap: _busy || (kind == 'proof_of_work' && count >= 3)
            ? null
            : () => _addDocument(kind),
        border: done
            ? DJ.teal
            : missing
            ? DJ.red
            : null,
        borderWidth: done || missing ? 2 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(icon, size: 46, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: dj(15, weight: 750)),
                      Text(
                        detail,
                        style: dj(
                          12.5,
                          color: missing ? DJ.red : DJ.mute,
                          weight: missing ? 650 : 400,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: busy
                      ? Spinner(key: ValueKey('busy-$kind'), size: 22)
                      : done
                      ? PopIn(
                          key: ValueKey('done-$kind-$count'),
                          child: Icon(
                            Symbols.check_circle_rounded,
                            fill: 1,
                            color: DJ.teal,
                            size: 28,
                          ),
                        )
                      : Icon(
                          Symbols.photo_camera_rounded,
                          key: ValueKey('add-$kind'),
                          color: DJ.mute,
                        ),
                ),
              ],
            ),
            _thumbs(kind),
          ],
        ),
      ),
    );
  }

  /// The pictures added for [kind]: tap to see one full size, or remove it.
  Widget _thumbs(String kind) {
    final docs = [
      for (final d in _documents)
        if (d.kind == kind && d.bytes != null) d,
    ];
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: DJ.sheetCurve,
      alignment: Alignment.topLeft,
      child: docs.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final d in docs)
                    PopIn(
                      key: ValueKey(d.id),
                      child: GestureDetector(
                        onTap: () async {
                          final remove = await viewPhoto(
                            context,
                            MemoryImage(d.bytes!),
                            title: _documentTitle(kind),
                            canRemove: !_busy,
                          );
                          if (remove && mounted) _removeDocument(d);
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(
                                d.bytes!,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                cacheWidth: 200,
                              ),
                            ),
                            if (!_busy)
                              Positioned(
                                top: -7,
                                right: -7,
                                child: GestureDetector(
                                  onTap: () async {
                                    if (await confirmRemovePhoto(context) &&
                                        mounted)
                                      _removeDocument(d);
                                  },
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: DJ.navy,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: DJ.paper,
                                        width: 2,
                                      ),
                                    ),
                                    child: Icon(
                                      Symbols.close_rounded,
                                      size: 14,
                                      color: DJ.paper,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  String _documentTitle(String kind) => switch (kind) {
    'selfie' => 'Your selfie',
    'certificate' => 'Your certificate',
    _ => 'Work photo',
  };

  /// Taken out of the registration (it isn't sent with it).
  void _removeDocument(_UploadedDocument d) {
    HapticFeedback.selectionClick();
    setState(() => _documents.remove(d));
  }

  /// Where the artisan is (required to register). When location is off or refused,
  /// explains it and opens the right settings page instead of just failing.
  Future<LatLng?> _locate() async {
    try {
      return await artisanSpot();
    } on String catch (message) {
      if (!mounted) return null;
      if (message == dualAppLocation) {
        await showDjSheet<void>(
          context,
          builder: (ctx) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Symbols.location_off_rounded, size: 40, color: DJ.gold),
              const SizedBox(height: 10),
              Text(
                'Open the main D-JOBS app',
                textAlign: TextAlign.center,
                style: djDisplay(22),
              ),
              const SizedBox(height: 8),
              Text(
                dualAppLocation,
                textAlign: TextAlign.center,
                style: dj(14, color: DJ.mute, height: 1.45),
              ),
              const SizedBox(height: 18),
              DjButton('OK', onPressed: () => Navigator.pop(ctx)),
            ],
          ),
        );
        return null;
      }
      final gpsOff = !await Geolocator.isLocationServiceEnabled();
      if (!mounted) return null;
      await showDjSheet<void>(
        context,
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Symbols.location_off_rounded, size: 40, color: DJ.gold),
            const SizedBox(height: 10),
            Text(
              gpsOff ? 'Turn on location' : 'Allow location for D-JOBS',
              textAlign: TextAlign.center,
              style: djDisplay(22),
            ),
            const SizedBox(height: 8),
            Text(
              gpsOff
                  ? 'Your phone’s location (GPS) is off. Turn it on, come back and tap “Use my current location” again.'
                  : 'D-JOBS needs your location once to register you and to send you jobs nearby. In Settings, tap Permissions → Location → Allow, then come back and tap “Use my current location” again.',
              textAlign: TextAlign.center,
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 18),
            DjButton(
              gpsOff ? 'Open location settings' : 'Open D-JOBS settings',
              icon: Symbols.settings_rounded,
              onPressed: () {
                Navigator.pop(ctx);
                gpsOff
                    ? Geolocator.openLocationSettings()
                    : Geolocator.openAppSettings();
              },
            ),
            const SizedBox(height: 6),
            DjButton(
              'Not now',
              variant: BtnVariant.ghost,
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );
      return null;
    }
  }

  /// The live face check is done on this phone (it may also be asked for when sending).
  bool _faceDone = false;

  /// The server still wants a separate selfie photo (it said so on sending).
  bool _selfieNeeded = false;

  /// Sent again once on its own after using the face check photo as the selfie.
  bool _selfieRetried = false;
  bool _faceResent = false;

  bool _isFaceCheck(ApiException e) =>
      (e.code ?? '').startsWith('FACE_CHECK') ||
      e.message.toLowerCase().contains('face check');

  Future<void> _showFaceWaiting(String serverMessage) {
    return showDjSheet<void>(
      context,
      builder: (sheetContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: DJ.gold.withValues(alpha: .14),
                  border: Border.all(color: DJ.gold, width: 2),
                ),
                child: Icon(
                  Symbols.hourglass_top_rounded,
                  size: 36,
                  color: DJ.gold,
                  fill: 1,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Face check sent',
              textAlign: TextAlign.center,
              style: djDisplay(22, weight: 800),
            ),
            const SizedBox(height: 8),
            Text(
              'Waiting for approval. We’ll send you an SMS when it’s done.',
              textAlign: TextAlign.center,
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 18),
            DjButton(
              'OK, got it',
              onPressed: () => Navigator.pop(sheetContext),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTooEarly(String detail) => showDjSheet<void>(
    context,
    builder: (sheet) => SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: PopIn(
              child: IconTile(
                Symbols.event_busy_rounded,
                size: 58,
                bg: DJ.goldSoft,
                fg: DJ.goldDeep,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Not yet',
            textAlign: TextAlign.center,
            style: djDisplay(22, weight: 800),
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute, height: 1.45),
          ),
          const SizedBox(height: 18),
          DjButton('OK', onPressed: () => Navigator.pop(sheet)),
        ],
      ),
    ),
  );

  /// Where the registration stands now (GET /artisans/me, else the account's answer).
  static Future<void> _reloadStatus(DjobsApi api, SessionStore session) async {
    try {
      final r = await api.getMyArtisanProfile();
      final a = r['artisan'];
      if (a is Map && session.me != null)
        session.updateFromServerProfile(Map<String, dynamic>.from(a));
    } on ApiException catch (e) {
      if (e.status != 404) return;
      try {
        final u = (await api.getMe())['user'];
        if (u is Map)
          session.applyAccountRegistration(Map<String, dynamic>.from(u));
      } on ApiException {
        // offline: the next refresh picks it up
      }
    } catch (_) {}
  }

  Future<bool> _doFaceCheck({
    ApiException? fromError,
    bool auto = false,
  }) async {
    if (fromError == null && (_needSpotFirst() || _managerLoading))
      return false;
    final card = _card.text.trim().toUpperCase();
    final ok = await openFaceCheck(
      context,
      fromError?.purpose ?? FaceCheckPurpose.registration,
      fromError: fromError,
      fullName: _name.text.trim(),
      ghanaCardNo: _cardOk ? card : null,
      onPhoto: _useFacePhoto,
      onGhanaCard: (c) {
        if (mounted && !_cardOk)
          setState(() => _card.text = GhanaCardFormatter.format(c));
      },
      autoContinue: auto,
    );
    if (ok && mounted) {
      HapticFeedback.mediumImpact();
      setState(() {
        _faceDone = true;
        _error = null;
      });
    }
    return ok;
  }

  Widget _faceCard() => Padding(
    key: _faceField,
    padding: const EdgeInsets.only(bottom: 12),
    child: DjCard(
      border: _faceDone
          ? DJ.green
          : _showMissing && !_selfieOk
          ? DJ.red
          : DJ.accent,
      borderWidth: 2,
      onTap: _busy ? null : () => _doFaceCheck(),
      child: Row(
        children: [
          IconTile(
            _faceDone
                ? Symbols.verified_user_rounded
                : Symbols.face_retouching_natural_rounded,
            size: 48,
            bg: _faceDone ? DJ.greenSoft : DJ.accentSoft,
            fg: _faceDone ? DJ.green : DJ.accent,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _faceDone ? 'Face check done' : 'Step 1 · Face check',
                  style: dj(15.5, weight: 800),
                ),
                Text(
                  _faceDone ? 'Thanks. Its photo is used as your selfie.' : 'A quick live check with your camera. It also takes your selfie.',
                  style: dj(12.5, color: DJ.mute),
                ),
                if (_showMissing && !_selfieOk)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Needed: tap here to do it',
                      style: dj(12.5, weight: 700, color: DJ.red),
                    ),
                  ),
              ],
            ),
          ),
          Icon(
            _faceDone
                ? Symbols.check_circle_rounded
                : Symbols.chevron_right_rounded,
            color: _faceDone ? DJ.green : DJ.faint,
            fill: 1,
          ),
        ],
      ),
    ),
  );

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final api = context.read<DjobsApi>();
      final session = context.read<SessionStore>();
      final me = session.me!;
      Json response;
      if (widget.resubmission) {
        _submissionKey ??= ApiClient.newKey();
        response = await api.resubmitKyc(
          _documents.map((document) => document.id).toList(),
          key: _submissionKey,
        );
      } else {
        final position = _spot!;
        _submissionKey ??= ApiClient.newKey();
        response = await api.registerArtisan({
          'full_name': _name.text.trim(),
          if (me.regionCode.isNotEmpty) 'region': me.regionCode,
          if (me.districtCode.isNotEmpty) 'district': me.districtCode,
          // Trades with their skills (new servers), else the older flat fields.
          if (me.tradesShape && me.tradePicks.isNotEmpty)
            'trades': [for (final p in me.tradePicks) p.toJson()]
          else
            ...legacyWorkFields(
              me.tradePicks.isNotEmpty
                  ? me.tradePicks
                  : [
                      TradePick(
                        me.tradeCode,
                        skills: me.skills,
                        newSkills: me.pendingSkills,
                      ),
                    ],
            ),
          'work_areas': me.areas,
          'years_experience': me.years,
          'ghana_card_no': _card.text.trim().toUpperCase(),
          'documents': _documents.map((document) => document.id).toList(),
          'momo': {
            'network': _network!,
            'number': GhanaPhone.digits(_momo.text),
          },
          'terms_version': me.termsVersion,
          'location': {
            'lat': position.latitude,
            'lng': position.longitude,
            if (_spotLabel != null && _spotLabel!.isNotEmpty)
              'address': _spotLabel,
          },
        }, key: _submissionKey);
      }

      final artisan = response['artisan'];
      if (artisan is! Map) {
        throw const FormatException(
          'The server did not return the artisan verification status.',
        );
      }
      session.updateFromServerProfile(
        Map<String, dynamic>.from(artisan),
        ghanaCard: widget.resubmission ? null : _card.text.trim().toUpperCase(),
        fresh: true,
      );
      _submissionKey = null;
      // The server's own words for the new state (title, message, next step).
      unawaited(_reloadStatus(api, session));
      FaceCheckPhoto.clear();
      if (!widget.resubmission)
        const FlutterSecureStorage()
            .delete(key: _spotKey)
            .catchError((Object _) {});
      if (widget.resubmission && mounted) {
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (e.status >= 400 && e.status < 500) {
        _submissionKey = null;
      }
      // Registering again too early (or already registered): say when, then show where it stands.
      if (e.status == 409 &&
          !widget.resubmission &&
          !(e.code ?? '').toUpperCase().contains('IDEMPOTEN') &&
          mounted) {
        setState(() => _busy = false);
        await _showTooEarly(e.message);
        if (mounted)
          await _reloadStatus(
            context.read<DjobsApi>(),
            context.read<SessionStore>(),
          );
        return;
      }
      // The server still wants a photo of the person (e.g. "Add one photo of yourself, taken
      // now."): with no selfie sent, any refusal of the documents brings the Selfie card back.
      final hasSelfie = _documents.any((d) => d.kind == 'selfie');
      final aboutDocs =
          e.fields.keys.any((k) => k.startsWith('documents')) ||
          RegExp(
            r'selfie|photo of yourself|your face',
            caseSensitive: false,
          ).hasMatch(_apiMessage(e));
      if (e.status == 422 && !hasSelfie && aboutDocs && mounted) {
        final photo = FaceCheckPhoto.recent;
        if (photo != null && !_selfieRetried) {
          _selfieRetried = true;
          setState(() => _busy = false);
          await _useFacePhoto(photo);
          if (mounted && _documents.any((d) => d.kind == 'selfie'))
            return _submit();
        }
        if (mounted) setState(() => _selfieNeeded = true);
      }
      // The server wants the live face check first: open it, then send again on its own.
      if (mounted && _isFaceCheck(e) && e.code != 'FACE_CHECK_REFUSED') {
        setState(() => _busy = false);
        final waiting = e.code == 'FACE_CHECK_IN_REVIEW';
        if (!waiting && !_faceResent) {
          final passed = await _doFaceCheck(fromError: e, auto: true);
          if (passed && mounted) {
            _faceResent = true;
            return _submit();
          }
          if (mounted)
            setState(
              () => _error =
                  'Tap “Face check” above to finish it, then send again.',
            );
          return;
        }
        // The face check is sent and a person must look at it first: say so, then take them out.
        _faceResent = false;
        if (mounted) await _showFaceWaiting(e.message);
        if (mounted && widget.resubmission) {
          Navigator.pop(context);
        } else if (mounted) {
          setState(
            () => _error =
                'Your face check is waiting for approval. We’ll SMS you.',
          );
        }
        return;
      }
      if (mounted) {
        setState(() => _error = _apiMessage(e));
      }
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } on String catch (e) {
      if (mounted) {
        setState(() => _error = e);
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not complete verification: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me!;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: widget.resubmission
                  ? 'Update your documents'
                  : 'Verify your identity',
              sub: widget.resubmission ? 'Requested by D-JOBS' : 'Step 2 of 3',
              // Back to step 1 (or out of the resubmission), keeping what was filled in.
              onBack: _busy
                  ? null
                  : () => widget.resubmission
                        ? Navigator.pop(context)
                        : context.read<SessionStore>().backToProfile(
                            ghanaCard: _card.text.trim(),
                          ),
            ),
            const OnboardingProgress(step: 2),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                children: [
                  Text(
                    widget.resubmission
                        ? 'Send the requested documents'
                        : 'Get your verified card',
                    style: h2Style,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.resubmission
                        ? (me.registration?.nextStep ==
                                      ArtisanRegistration.sendMore &&
                                  me.registration!.message.isNotEmpty
                              ? me.registration!.message
                              : me.kycInfoRequest ??
                                    'Upload the documents requested by our verification team.')
                        : 'Enter your Ghana Card number, take a selfie and add proof of your work. Our team reviews it before you go live.',
                    style: leadStyle,
                  ),
                  const SizedBox(height: 22),
                  if (!widget.resubmission) ...[
                    DjField(
                      key: _cardField,
                      label: 'Ghana Card number',
                      helper: 'Type the 10 numbers after GHA-. The dash is added for you.',
                      child: DjInput(
                        controller: _card,
                        hint: 'GHA-712345678-9',
                        prefixIcon: Symbols.badge_rounded,
                        mono: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [GhanaCardFormatter()],
                        error: _showMissing && _card.text.trim().isEmpty
                            ? 'Enter your Ghana Card number'
                            : (_card.text.isNotEmpty &&
                                          _card.text.length >= 15 ||
                                      _showMissing) &&
                                  !_cardOk
                            ? 'Check the format: GHA-#########-#'
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    DjField(
                      key: _momoField,
                      label: 'Payout mobile money',
                      helper: 'Choose your network and the number where you receive earnings.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: DjCard(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  border: _showMissing && _network == null
                                      ? DJ.red
                                      : null,
                                  borderWidth: _showMissing && _network == null
                                      ? 2
                                      : 1,
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: _network,
                                      isExpanded: true,
                                      hint: Text(
                                        'Network',
                                        style: dj(13, color: DJ.mute),
                                      ),
                                      items: [
                                        for (final network in const [
                                          ('mtn', 'MTN'),
                                          ('telecel', 'Telecel'),
                                          ('airteltigo', 'AirtelTigo'),
                                        ])
                                          DropdownMenuItem(
                                            value: network.$1,
                                            child: Text(
                                              network.$2,
                                              style: dj(13, weight: 650),
                                            ),
                                          ),
                                      ],
                                      onChanged: (value) =>
                                          setState(() => _network = value),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: DjInput(
                                  controller: _momo,
                                  hint: '024 555 0127',
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [GhanaPhoneFormatter()],
                                  error: _showMissing && !_momoNumberOk
                                      ? (_momo.text.trim().isEmpty
                                            ? 'Enter your MoMo number'
                                            : 'Check the number')
                                      : null,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            ],
                          ),
                          if (_showMissing && _network == null)
                            _missingNote('Choose your MoMo network.'),
                        ],
                      ),
                    ),
                  ],
                  if (!widget.resubmission) _spotCard(),
                  if (!widget.resubmission &&
                      (_managerLoading || _managerChecked))
                    _managerCard(),
                  _faceCard(),
                  // After the face check its photo is the selfie: only ask if the server still wants one.
                  if (!_faceDone || _selfieNeeded)
                    _documentCard(
                      'selfie',
                      Symbols.face_rounded,
                      'Selfie',
                      _faceDone
                          ? 'Take one quick photo of your face now'
                          : 'Or do the face check above instead',
                    ),
                  _documentCard(
                    'proof_of_work',
                    Symbols.construction_rounded,
                    'Work photos',
                    'Photos of past jobs',
                    multiple: true,
                  ),
                  _documentCard(
                    'certificate',
                    Symbols.workspace_premium_rounded,
                    'Certificate instead',
                    'Photo of your certificate',
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    ErrorBanner(_error!),
                  ],
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Symbols.lock_rounded, size: 17, color: DJ.mute),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Each image must be 5 MB or smaller. Your location and verification documents are for the D-JOBS team, not customers.',
                          style: dj(12.5, color: DJ.mute, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            FooterBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_canSubmit && !_busy) ...[
                    RegistrationContinueHint(
                      message: _uploading.isNotEmpty
                          ? 'Wait for document uploads to finish.'
                          : _missingRequirements.take(2).join(' · ') +
                                (_missingRequirements.length > 2
                                    ? ' · +${_missingRequirements.length - 2} more'
                                    : ''),
                    ),
                    const SizedBox(height: 8),
                  ],
                  DjButton(
                    widget.resubmission ? 'Send updated documents' : 'Continue',
                    loading: _busy,
                    onPressed: _busy || _uploading.isNotEmpty
                        ? null
                        : _continue,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

List<String> artisanRegistrationMissingRequirements({
  required bool resubmission,
  required bool fullNameValid,
  required bool ghanaCardValid,
  required bool hasLocation,
  required bool hasMobileMoneyNetwork,
  required bool validMobileMoneyNumber,
  required bool hasRegionOrDistrict,
  required bool hasTrade,
  required bool acceptedTerms,
  required bool hasSelfie,
  required int workPhotoCount,
  required bool hasCertificate,
  required int resubmittedDocumentCount,
}) {
  if (resubmission) {
    return resubmittedDocumentCount > 0
        ? const []
        : ['Upload at least one requested document'];
  }
  return [
    if (!fullNameValid) 'Enter your full name as on your Ghana Card',
    if (!ghanaCardValid) 'Enter a valid Ghana Card number',
    if (!hasLocation) 'Choose where you are based',
    if (!hasMobileMoneyNetwork) 'Choose your MoMo network',
    if (!validMobileMoneyNumber) 'Enter a valid MoMo number',
    if (!hasRegionOrDistrict) 'Choose your region or district',
    if (!hasTrade) 'Choose a service',
    if (!acceptedTerms) 'Accept the artisan terms',
    if (!hasSelfie) 'Upload your selfie',
    if (!hasCertificate && workPhotoCount < 2)
      'Upload 2 work photos or a certificate',
  ];
}

class _UploadedDocument {
  const _UploadedDocument(this.kind, this.id, [this.bytes]);
  final String kind, id;

  /// The picture itself, to show it again (null for one sent before this screen opened).
  final Uint8List? bytes;
}

/// Ghana Card numbers as people type them: digits only in, `GHA-123456789-0` out.
class GhanaCardFormatter extends TextInputFormatter {
  static String format(String raw) {
    final d = raw.replaceAll(RegExp(r'\D'), '');
    final digits = d.length > 10 ? d.substring(0, 10) : d;
    if (digits.isEmpty) return 'GHA-';
    if (digits.length <= 9) return 'GHA-$digits';
    return 'GHA-${digits.substring(0, 9)}-${digits.substring(9)}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = format(newValue.text);
    // Deleting the dash before the last digit removes that digit too.
    if (newValue.text.length < oldValue.text.length && text == oldValue.text) {
      final d = oldValue.text.replaceAll(RegExp(r'\D'), '');
      text = format(d.isEmpty ? '' : d.substring(0, d.length - 1));
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
