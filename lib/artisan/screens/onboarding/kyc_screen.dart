import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/ghana_phone.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:djobs/core/data/models.dart' show Address;
import 'package:djobs/customer/screens/onboarding/add_address_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart';
import 'package:djobs/core/widgets/ui.dart';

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
  final _partnerCode = TextEditingController();
  Json? _partner;
  String? _partnerError, _confirmedPartnerCode;
  bool _partnerChecking = false;
  Timer? _partnerDebounce;
  String _partnerCheckValue = '';
  static const _spotKey = 'artisan_signup_spot';

  static final _cardRe = RegExp(r'^GHA-\d{9}-\d$');
  bool get _cardOk => _cardRe.hasMatch(_card.text.trim().toUpperCase());
  int _count(String kind) =>
      _documents.where((document) => document.kind == kind).length;
  bool get _evidenceOk =>
      _count('certificate') > 0 || _count('proof_of_work') >= 2;
  bool get _canSubmit {
    final me = context.read<SessionStore>().me;
    if (_busy || _uploading.isNotEmpty || me == null) return false;
    if (widget.resubmission) return _documents.isNotEmpty;
    return _cardOk &&
        _name.text.trim().split(RegExp(r'\s+')).where((w) => w.length >= 2).length >= 2 &&
        _spot != null &&
        GhanaPhone.valid(_momo.text) &&
        _network != null &&
        (me.districtCode.isNotEmpty || me.regionCode.isNotEmpty) &&
        me.tradeCode.isNotEmpty &&
        me.termsVersion.isNotEmpty &&
        _documents.any((document) => document.kind == 'selfie') &&
        _evidenceOk;
  }

  @override
  void initState() {
    super.initState();
    final me = context.read<SessionStore>().me!;
    _name = TextEditingController(text: me.name);
    _card = TextEditingController(text: GhanaCardFormatter.format(me.ghanaCard));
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
  }

  Future<void> _keepSpot(LatLng at, String? label) async {
    setState(() {
      _spot = at;
      _spotLabel = label;
      _error = null;
    });
    await const FlutterSecureStorage().write(key: _spotKey, value: '${at.latitude}|${at.longitude}|${label ?? ''}').catchError((Object _) {});
    _findManager(at);
  }

  String _partnerAlphanumeric(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  void _partnerChanged(String value) {
    _partnerDebounce?.cancel();
    final normalized = _partnerAlphanumeric(value);
    if (_confirmedPartnerCode != null &&
        normalized != _partnerAlphanumeric(_confirmedPartnerCode!)) {
      setState(() {
        _confirmedPartnerCode = null;
        _partner = null;
      });
    } else if (normalized.isEmpty) {
      setState(() {
        _confirmedPartnerCode = null;
        _partner = null;
        _partnerError = null;
      });
    }
    if (normalized.length < 10 ||
        normalized == _partnerCheckValue ||
        _partnerChecking) {
      return;
    }
    _partnerDebounce = Timer(const Duration(milliseconds: 450), () {
      _checkPartnerCode(value);
    });
  }

  Future<void> _checkPartnerCode(String value) async {
    if (!mounted || widget.resubmission) return;
    final normalized = _partnerAlphanumeric(value);
    if (normalized.length < 10) return;
    _partnerCheckValue = normalized;
    setState(() {
      _partnerChecking = true;
      _partnerError = null;
    });
    try {
      final response =
          await context.read<DjobsApi>().checkPartnerCode(value.trim());
      if (!mounted) return;
      setState(() {
        _partner = response['data'] is Map
            ? Map<String, dynamic>.from(response['data'] as Map)
            : null;
        _confirmedPartnerCode = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _partner = null;
        _partnerError =
            e.fields['partner_code']?.firstOrNull ?? e.message;
      });
    } finally {
      if (mounted) setState(() => _partnerChecking = false);
    }
  }

  Widget _partnerCodeCard() {
    return DjField(
      label: 'Partner code',
      helper:
          'Optional. If you have one, enter it to choose your partner manager.',
      bottom: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjInput(
            controller: _partnerCode,
            hint: 'GA-AMA-0001-5',
            prefixIcon: Symbols.badge_rounded,
            mono: true,
            textCapitalization: TextCapitalization.characters,
            autofillHints: const [],
            onChanged: _partnerChanged,
            suffix: _partnerChecking
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _confirmedPartnerCode != null
                ? Icon(
                    Symbols.check_circle_rounded,
                    color: DJ.teal,
                    fill: 1,
                  )
                : null,
            error: _partnerError,
          ),
          if (_partner != null) ...[
            const SizedBox(height: 10),
            DjCard(
              padding: const EdgeInsets.all(14),
              border: DJ.teal,
              borderWidth: 1.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Is this your partner manager?',
                    style: dj(14, weight: 800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    (_partner?['business_name'] as String?)?.trim().isNotEmpty == true
                        ? _partner!['business_name'] as String
                        : (_partner?['name'] as String?) ?? 'Partner manager',
                    style: dj(16, weight: 800, color: DJ.navy),
                  ),
                  if (_confirmedPartnerCode == null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DjButton(
                            'Yes',
                            icon: Symbols.check_rounded,
                            onPressed: () => setState(() {
                              _confirmedPartnerCode =
                                  _partnerCode.text.trim();
                              _partnerError = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DjButton(
                            'No',
                            variant: BtnVariant.secondary,
                            onPressed: () => setState(() {
                              _partner = null;
                              _confirmedPartnerCode = null;
                              _partnerCode.clear();
                              _partnerCheckValue = '';
                            }),
                          ),
                        ),
                      ],
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Confirmed · this partner manager will approve you',
                        style: dj(12.5, weight: 700, color: DJ.teal),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _findManager(LatLng at) async {
    setState(() => _managerLoading = true);
    try {
      final r = await context.read<DjobsApi>().closestPartnerManager(at.latitude, at.longitude);
      if (!mounted) return;
      setState(() {
        _manager = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : null;
        _managerChecked = true;
      });
    } on ApiException {
      // not on this server yet: say nothing
    } finally {
      if (mounted) setState(() => _managerLoading = false);
    }
  }

  Widget _managerCard() {
    final m = _manager;
    String text(Object? v) => v is Map ? '${v['name'] ?? ''}' : '${v ?? ''}';
    final sub = [text(m?['phone']), text(m?['region']), text(m?['district'])].where((s) => s.isNotEmpty && s != 'null').join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DjCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: DJ.accentSoft, shape: BoxShape.circle),
              child: _managerLoading ? const Padding(padding: EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Symbols.support_agent_rounded, color: DJ.accent, fill: 1),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your partner manager', style: dj(12, color: DJ.mute, weight: 650)),
                  Text(_managerLoading ? 'Finding the one near you…' : (m == null ? 'Not assigned yet' : text(m['name']).isEmpty ? 'Assigned' : text(m['name'])), style: dj(15, weight: 800)),
                  Text(
                    m == null ? 'D-JOBS assigns one near you soon. They approve your account.' : '${sub.isEmpty ? '' : '$sub\n'}They approve your account. Assigned by D-JOBS.',
                    style: dj(12.5, color: DJ.mute, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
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
    await _keepSpot(at, s == null ? null : [s.line, s.area].where((x) => x.isNotEmpty).join(', '));
  }

  Future<void> _pickOnMap() async {
    final a = await Navigator.of(context).push<Address>(MaterialPageRoute(builder: (_) => AddAddressScreen(pickOnly: true, title: 'Where are you based?')));
    if (a == null || a.lat == null || a.lng == null || !mounted) return;
    await _keepSpot(LatLng(a.lat!, a.lng!), [a.line, a.area].where((x) => x.isNotEmpty).join(', '));
  }

  Widget _spotCard() {
    final at = _spot;
    return DjField(
      label: 'Where are you based?',
      helper: 'We use this to send you jobs nearby. Customers don’t see it.',
      child: DjCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (at != null) ...[
              SpotMap(key: ValueKey(at), at: at, height: 130, title: _spotLabel ?? 'Your base'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Symbols.check_circle_rounded, size: 18, fill: 1, color: DJ.green),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_spotLabel ?? 'Location saved', maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(13.5, weight: 650))),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: DjButton(
                    _locating ? 'Finding you…' : (at == null ? 'Use my location' : 'Update'),
                    loading: _locating,
                    height: 44,
                    icon: Symbols.my_location_rounded,
                    onPressed: _locating || _busy ? null : _useHere,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DjButton('Pick on map', variant: BtnVariant.secondary, height: 44, icon: Symbols.map_rounded, onPressed: _locating || _busy ? null : _pickOnMap),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _partnerDebounce?.cancel();
    _partnerCode.dispose();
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

  Future<void> _addDocument(String kind) async {
    if (_uploading.contains(kind) ||
        (kind == 'proof_of_work' && _count(kind) >= 3)) {
      return;
    }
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
        _documents.add(_UploadedDocument(kind, uploaded['id'] as String));
        _error = null;
      });
      _uploadKeys.remove(actionKey);
      HapticFeedback.lightImpact();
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
    final detail = switch (kind) {
      'proof_of_work' => '$count of 2 required · up to 3 photos',
      'certificate' =>
        count > 0
            ? 'Uploaded · can replace'
            : 'Alternative to 2 work photos · photo of certificate',
      _ => count > 0 ? 'Uploaded · tap to replace' : subtitle,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DjCard(
        onTap: _busy || (kind == 'proof_of_work' && count >= 3)
            ? null
            : () => _addDocument(kind),
        border: done ? DJ.teal : null,
        borderWidth: done ? 2 : 1,
        child: Row(
          children: [
            IconTile(icon, size: 46, radius: 14),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: dj(15, weight: 750)),
                  Text(detail, style: dj(12.5, color: DJ.mute)),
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
      ),
    );
  }

  /// Where the artisan is (required to register). When location is off or refused,
  /// explains it and opens the right settings page instead of just failing.
  Future<LatLng?> _locate() async {
    try {
      return await artisanSpot();
    } on String catch (message) {
      if (!mounted) return null;
      if (message == dualAppLocation) {
        // This phone copy can't read GPS: pin it on the map instead.
        await _pickOnMap();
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
            Text(gpsOff ? 'Turn on location' : 'Allow location for D-JOBS', textAlign: TextAlign.center, style: djDisplay(22)),
            const SizedBox(height: 8),
            Text(
              gpsOff
                  ? 'Your phone’s location (GPS) is off. Turn it on, come back and tap Submit again.'
                  : 'D-JOBS needs your location once to register you and to send you jobs nearby. In Settings, tap Permissions → Location → Allow, then come back and tap Submit again.',
              textAlign: TextAlign.center,
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 18),
            DjButton(
              gpsOff ? 'Open location settings' : 'Open D-JOBS settings',
              icon: Symbols.settings_rounded,
              onPressed: () {
                Navigator.pop(ctx);
                gpsOff ? Geolocator.openLocationSettings() : Geolocator.openAppSettings();
              },
            ),
            const SizedBox(height: 8),
            DjButton('Pick my location on the map instead', variant: BtnVariant.secondary, icon: Symbols.map_rounded, onPressed: () {
              Navigator.pop(ctx);
              _pickOnMap();
            }),
            const SizedBox(height: 6),
            DjButton('Not now', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      );
      return null;
    }
  }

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
          'categories': me.tradeCodes.isEmpty ? [me.tradeCode] : me.tradeCodes,
          'skills': me.skills,
          'new_skills': [
            for (final skill in me.pendingSkills)
              {'name': skill, 'category': me.tradeCode},
          ],
          'work_areas': me.areas,
          'years_experience': me.years,
          'ghana_card_no': _card.text.trim().toUpperCase(),
          'documents': _documents.map((document) => document.id).toList(),
          'momo': {'network': _network!, 'number': GhanaPhone.digits(_momo.text)},
          'terms_version': me.termsVersion,
          'location': {'lat': position.latitude, 'lng': position.longitude, if (_spotLabel != null && _spotLabel!.isNotEmpty) 'address': _spotLabel},
          if (_confirmedPartnerCode != null)
            'partner_code': _confirmedPartnerCode,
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
      );
      _submissionKey = null;
      if (!widget.resubmission) const FlutterSecureStorage().delete(key: _spotKey).catchError((Object _) {});
      if (widget.resubmission && mounted) {
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (e.status >= 400 && e.status < 500) {
        _submissionKey = null;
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
              sub: widget.resubmission ? 'Requested by D-JOBS' : 'Step 2 of 2',
              // Back to step 1 (or out of the resubmission), keeping what was filled in.
              onBack: _busy
                  ? null
                  : () => widget.resubmission
                        ? Navigator.pop(context)
                        : context.read<SessionStore>().backToProfile(ghanaCard: _card.text.trim()),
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
                        ? (me.kycInfoRequest ??
                              'Upload the documents requested by our verification team.')
                        : 'Enter your Ghana Card number, take a selfie and add proof of your work. Our team reviews it before you go live.',
                    style: leadStyle,
                  ),
                  const SizedBox(height: 22),
                  if (!widget.resubmission) ...[
                    DjField(
                      label: 'Ghana Card number',
                      helper: 'Type the 10 numbers after GHA-. The dash is added for you.',
                      child: DjInput(
                        controller: _card,
                        hint: 'GHA-712345678-9',
                        prefixIcon: Symbols.badge_rounded,
                        mono: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [GhanaCardFormatter()],
                        error:
                            _card.text.isNotEmpty &&
                                _card.text.length >= 15 &&
                                !_cardOk
                            ? 'Check the format: GHA-#########-#'
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    DjField(
                      label: 'Payout mobile money',
                      helper: 'Choose your network and the number where you receive earnings.',
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DjCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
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
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _partnerCodeCard(),
                  ],
                  if (!widget.resubmission) _spotCard(),
                  if (!widget.resubmission &&
                      _confirmedPartnerCode == null &&
                      (_managerLoading || _managerChecked))
                    _managerCard(),
                  _documentCard(
                    'selfie',
                    Symbols.face_rounded,
                    'Selfie',
                    'Take a clear photo of your face',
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
                    'Photo of your trade certificate',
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
              child: DjButton(
                widget.resubmission
                    ? 'Send updated documents'
                    : 'Submit for review',
                loading: _busy,
                onPressed: _canSubmit ? _submit : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadedDocument {
  const _UploadedDocument(this.kind, this.id);
  final String kind, id;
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
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var text = format(newValue.text);
    // Deleting the dash before the last digit removes that digit too.
    if (newValue.text.length < oldValue.text.length && text == oldValue.text) {
      final d = oldValue.text.replaceAll(RegExp(r'\D'), '');
      text = format(d.isEmpty ? '' : d.substring(0, d.length - 1));
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
