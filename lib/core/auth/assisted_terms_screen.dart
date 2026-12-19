import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/terms_kit.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class AssistedTermsScreen extends StatefulWidget {
  const AssistedTermsScreen({super.key, required this.role, required this.data});
  final String role;
  final Json data;

  @override
  State<AssistedTermsScreen> createState() => _AssistedTermsScreenState();
}

class _AssistedTermsScreenState extends State<AssistedTermsScreen> {
  late final _helperName = TextEditingController();
  late final _helperPhone = TextEditingController();
  late final _staffCode = TextEditingController();
  late final _smsCode = TextEditingController();
  late final _personName = TextEditingController(text: context.read<AccountStore>().name);
  final _ghanaCard = TextEditingController();
  String _helperKind = 'other';
  String _language = 'English';
  bool _codeSent = false;
  bool _helperDeclares = false, _adult = false, _terms = false, _privacy = false, _biometric = false, _marketing = false;
  bool _busy = false;
  String? _error;
  final _picker = ImagePicker();
  Uint8List? _mark;
  String _markName = 'thumbprint.jpg';
  late final List<int?> _answers = List<int?>.filled(_checks.length, null);

  List<Json> get _checks => (widget.data['checks'] as List? ?? const []).whereType<Json>().toList();
  List<String> get _languages => (widget.data['languages'] as List? ?? const ['English']).whereType<String>().toList();
  List<Json> get _points => (widget.data['points'] as List? ?? const []).whereType<Json>().toList();

  @override
  void dispose() {
    _helperName.dispose();
    _helperPhone.dispose();
    _staffCode.dispose();
    _smsCode.dispose();
    _personName.dispose();
    _ghanaCard.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final helper = _helperDetails;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().sendAssistedTermsCode(helper);
      if (mounted) setState(() => _codeSent = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Json get _helperDetails => {
    'kind': _helperKind,
    'name': _helperName.text.trim(),
    'phone': _helperPhone.text.trim(),
    if (_helperKind != 'other' && _staffCode.text.trim().isNotEmpty) 'code': _staffCode.text.trim(),
  };

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = context.read<DjobsApi>();
      final fields = <String, dynamic>{
        'version': widget.data['version'],
        'language': _language,
        'name': _personName.text.trim(),
        if (_ghanaCard.text.trim().isNotEmpty) 'ghana_card_no': _ghanaCard.text.trim(),
        'points_explained': _points.length,
        'answers': _answers.map((answer) => answer!).toList(),
        'mark_kind': 'thumb',
        'code': _smsCode.text.trim(),
        'helper_declares': _helperDeclares,
        'adult': _adult,
        'terms': _terms,
        'privacy': _privacy,
        if (widget.role == 'artisan') 'biometric': _biometric,
        'marketing_sms': _marketing,
        'helper': _helperDetails,
      };
      await api.acceptTermsAssisted(
        widget.role,
        fields,
        ApiFile('mark', _markName, _mark!),
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _captureMark() async {
    try {
      final photo = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 1600);
      if (photo == null) {
        return;
      }
      final bytes = await photo.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) {
          setState(() => _error = 'The photo must be under 5 MB. Please take it again with lower image detail.');
        }
        return;
      }
      if (mounted) {
        setState(() {
          _mark = bytes;
          _markName = photo.name;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not capture the thumbprint photo: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final checks = _checks;
    final completeAnswers = _answers.every((answer) => answer != null);
    final canSendCode = _helperName.text.trim().isNotEmpty &&
        _helperPhone.text.replaceAll(RegExp(r'\D'), '').length >= 9 &&
        (_helperKind == 'other' || _staffCode.text.trim().isNotEmpty);
    final canSubmit = _codeSent &&
        RegExp(r'^\d{6}$').hasMatch(_smsCode.text.trim()) &&
        _personName.text.trim().isNotEmpty &&
        completeAnswers &&
        _mark != null &&
        _helperDeclares &&
        _adult &&
        _terms &&
        _privacy &&
        (widget.role != 'artisan' || _biometric);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Terms with a helper', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
                children: [
                  const Reveal(
                    child: TermsHero(
                      icon: Symbols.record_voice_over_rounded,
                      title: 'Agree with a helper',
                      body: 'A partner manager or someone you trust reads the agreement aloud and helps you answer. A code to your own phone confirms it’s you.',
                    ),
                  ),
                  SectionLabel('Helper'),
                  DropdownButtonFormField<String>(
                    initialValue: _helperKind,
                    decoration: const InputDecoration(labelText: 'Helper type'),
                    items: const [
                      DropdownMenuItem(value: 'other', child: Text('Someone I trust')),
                      DropdownMenuItem(value: 'pm', child: Text('Partner manager')),
                      DropdownMenuItem(value: 'staff', child: Text('D-JOBS staff')),
                    ],
                    onChanged: _codeSent ? null : (v) => setState(() => _helperKind = v ?? 'other'),
                  ),
                  const SizedBox(height: 8),
                  DjInput(controller: _helperName, hint: 'Helper’s full name', onChanged: _codeSent ? null : (_) => setState(() {})),
                  const SizedBox(height: 8),
                  DjInput(controller: _helperPhone, hint: 'Helper’s phone number', keyboardType: TextInputType.phone, onChanged: _codeSent ? null : (_) => setState(() {})),
                  if (_helperKind != 'other') ...[
                    const SizedBox(height: 8),
                    DjInput(controller: _staffCode, hint: 'Helper’s staff / partner code', onChanged: _codeSent ? null : (_) => setState(() {})),
                  ],
                  if (!_codeSent) ...[
                    const SizedBox(height: 12),
                    DjButton('Send verification code', loading: _busy, onPressed: canSendCode && !_busy ? _sendCode : null),
                  ] else ...[
                    const SizedBox(height: 8),
                    DjCard(color: DJ.tealSoft, child: Text('We sent a code to your own phone. Enter it below to confirm this agreement.', style: dj(13, color: DJ.teal, height: 1.4))),
                    SectionLabel('Your details'),
                    DjInput(controller: _smsCode, hint: 'Code sent to your phone', keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
                    const SizedBox(height: 8),
                    DjInput(controller: _personName, hint: 'Your full name', onChanged: (_) => setState(() {})),
                    const SizedBox(height: 8),
                    DjInput(controller: _ghanaCard, hint: 'Ghana Card number (optional)'),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _languages.contains(_language) ? _language : _languages.first,
                      decoration: const InputDecoration(labelText: 'Language read aloud'),
                      items: [for (final language in _languages) DropdownMenuItem(value: language, child: Text(language))],
                      onChanged: (v) => setState(() => _language = v ?? _language),
                    ),
                    SectionLabel('Points explained'),
                    for (final point in _points)
                      DjCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${point['title'] ?? ''}', style: dj(14, weight: 750)), const SizedBox(height: 4), Text('${point['text'] ?? ''}', style: dj(12.5, color: DJ.mute, height: 1.4))]),
                      ),
                    for (final (i, check) in checks.indexed) ...[
                      SectionLabel('${i + 1}. ${check['question'] ?? 'Check your understanding'}', top: 16),
                      for (final (optionIndex, option) in ((check['options'] as List? ?? const []).whereType<String>().indexed))
                        AgreeTile(
                          label: option,
                          value: _answers[i] == optionIndex,
                          onChanged: (_) => setState(() => _answers[i] = optionIndex),
                        ),
                    ],
                    SectionLabel('Your mark'),
                    Text('Take a clear photo of your thumbprint on a clean surface. The image is included with this agreement.', style: dj(13, color: DJ.mute, height: 1.4)),
                    const SizedBox(height: 8),
                    if (_mark != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(_mark!, height: 150, width: double.infinity, fit: BoxFit.cover),
                      ),
                    const SizedBox(height: 8),
                    DjButton(_mark == null ? 'Capture thumbprint photo' : 'Retake thumbprint photo', icon: Symbols.photo_camera_rounded, variant: BtnVariant.secondary, height: 46, onPressed: _busy ? null : _captureMark),
                    _AgreementCheck('The helper read these points faithfully and took no payment.', _helperDeclares, (v) => setState(() => _helperDeclares = v)),
                    _AgreementCheck('I am 18 or older and the details I provided are true.', _adult, (v) => setState(() => _adult = v)),
                    _AgreementCheck('I agree to the Terms of Use.', _terms, (v) => setState(() => _terms = v)),
                    _AgreementCheck('I have read and agree to the Privacy Policy.', _privacy, (v) => setState(() => _privacy = v)),
                    if (widget.role == 'artisan') _AgreementCheck('I consent to biometric verification for my artisan account.', _biometric, (v) => setState(() => _biometric = v)),
                    _AgreementCheck('I would like to receive optional marketing messages.', _marketing, (v) => setState(() => _marketing = v), optional: true),
                    if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: dj(13, color: DJ.red))),
                    const SizedBox(height: 12),
                    DjButton('Accept and continue', loading: _busy, onPressed: canSubmit && !_busy ? _submit : null),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

}

class _AgreementCheck extends StatelessWidget {
  const _AgreementCheck(this.label, this.value, this.onChanged, {this.optional = false});
  final String label;
  final bool value, optional;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => AgreeTile(label: label, value: value, onChanged: onChanged, optional: optional);
}

