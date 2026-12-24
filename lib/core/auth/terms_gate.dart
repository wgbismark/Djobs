import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/auth/account.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/assisted_terms_screen.dart';
import 'package:djobs/core/auth/terms_kit.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class TermsGate extends StatefulWidget {
  const TermsGate({super.key, required this.role, required this.child});
  final String role;
  final Widget child;

  @override
  State<TermsGate> createState() => _TermsGateState();
}

class _TermsGateState extends State<TermsGate> {
  late Future<Json> _terms;
  String _language = 'English';

  /// The terms in the chosen language, when the server sent them.
  Json? _inLanguage;
  bool _switching = false;
  bool _adult = false, _termsAccepted = false, _privacyAccepted = false, _biometric = false, _marketing = false, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _terms = context.read<DjobsApi>().getTerms(widget.role);
  }

  Future<void> _retry() async {
    setState(() {
      _error = null;
      _terms = context.read<DjobsApi>().getTerms(widget.role);
    });
  }

  Future<void> _accept(Json data) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().acceptTerms(widget.role, {
        'version': data['version'],
        'language': _language,
        'adult': _adult,
        'terms': _termsAccepted,
        'privacy': _privacyAccepted,
        if (widget.role == 'artisan') 'biometric': _biometric,
        'marketing_sms': _marketing,
      });
      if (mounted) setState(() => _terms = Future<Json>.value({'data': {...data, 'accepted': true}}));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Asks for the terms in [language]; keeps the ones on screen if the server has no copy.
  Future<void> _changeLanguage(String language) async {
    if (language == _language || _switching) return;
    setState(() {
      _language = language;
      _switching = true;
    });
    try {
      final r = await context.read<DjobsApi>().getTerms(widget.role, language: language);
      if (!mounted || _language != language) return;
      final d = r['data'] is Json ? r['data'] as Json : r;
      setState(() => _inLanguage = d['points'] is List ? d : null);
    } on ApiException {
      if (mounted) setState(() => _inLanguage = null);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _acceptAssisted(Json data) async {
    final accepted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AssistedTermsScreen(role: widget.role, data: data)),
    );
    if (accepted == true && mounted) await _retry();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: _terms,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        // Signed out on the server (e.g. the session ended): sign the app out too.
        final err = snapshot.error;
        if (err is ApiException && err.signedOut) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.read<AccountStore>().signOut();
          });
          return Scaffold(body: Center(child: Spinner()));
        }
        final message = snapshot.error is ApiException ? (snapshot.error as ApiException).message : 'Could not load the current terms.';
        return _TermsUnavailable(message: message, onRetry: _retry);
      }
      if (!snapshot.hasData) return Scaffold(body: Center(child: Spinner()));
      final response = snapshot.data!;
      final data = response['data'] is Json ? response['data'] as Json : response;
      if (data['accepted'] == true) return widget.child;
      return _TermsPage(
        role: widget.role,
        data: data,
        shown: _inLanguage,
        switching: _switching,
        language: _language,
        adult: _adult,
        termsAccepted: _termsAccepted,
        privacyAccepted: _privacyAccepted,
        biometric: _biometric,
        marketing: _marketing,
        saving: _saving,
        error: _error,
        onLanguage: (v) => _changeLanguage(v),
        onAdult: (v) => setState(() => _adult = v),
        onTerms: (v) => setState(() => _termsAccepted = v),
        onPrivacy: (v) => setState(() => _privacyAccepted = v),
        onBiometric: (v) => setState(() => _biometric = v),
        onMarketing: (v) => setState(() => _marketing = v),
        onAccept: () => _accept(data),
        onAssisted: () => _acceptAssisted(data),
      );
    },
  );
}

class _TermsUnavailable extends StatelessWidget {
  const _TermsUnavailable({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.cloud_off_rounded, color: DJ.mute, size: 42),
              const SizedBox(height: 14),
              Text('Terms are unavailable', style: dj(20, weight: 800)),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center, style: dj(14, color: DJ.mute, height: 1.45)),
              const SizedBox(height: 18),
              DjButton('Try again', onPressed: onRetry),
            ],
          ),
        ),
      ),
    ),
  );
}

class _TermsPage extends StatelessWidget {
  const _TermsPage({
    required this.role,
    required this.data,
    this.shown,
    this.switching = false,
    required this.language,
    required this.adult,
    required this.termsAccepted,
    required this.privacyAccepted,
    required this.biometric,
    required this.marketing,
    required this.saving,
    required this.error,
    required this.onLanguage,
    required this.onAdult,
    required this.onTerms,
    required this.onPrivacy,
    required this.onBiometric,
    required this.onMarketing,
    required this.onAccept,
    required this.onAssisted,
  });
  final String role, language;
  final Json data;

  /// The same terms in the chosen language (null: show [data]).
  final Json? shown;
  final bool switching;
  final bool adult, termsAccepted, privacyAccepted, biometric, marketing, saving;
  final String? error;
  final ValueChanged<String> onLanguage;
  final ValueChanged<bool> onAdult, onTerms, onPrivacy, onBiometric, onMarketing;
  final VoidCallback onAccept, onAssisted;

  bool get _artisan => role == 'artisan';
  List<bool> get _required => [adult, termsAccepted, privacyAccepted, if (_artisan) biometric];
  bool get _ready => _required.every((v) => v);

  void _all(bool v) {
    onAdult(v);
    onTerms(v);
    onPrivacy(v);
    if (_artisan) onBiometric(v);
  }

  @override
  Widget build(BuildContext context) {
    final view = shown ?? data;
    final points = view['points'] is List ? (view['points'] as List).whereType<Json>().toList() : const <Json>[];
    final english = TermsLanguages.label(language) == 'English';
    final notTranslated = !english && !switching && (shown == null || (shown!['language'] is String && TermsLanguages.label(shown!['language'] as String) != TermsLanguages.label(language)));
    final languages = data['languages'] is List ? (data['languages'] as List).whereType<String>().toList() : const ['English'];
    final docs = data['documents'] is List ? (data['documents'] as List).whereType<String>().toList() : const <String>[];
    final done = _required.where((v) => v).length;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Before you start', sub: _artisan ? 'Artisan agreement' : 'Customer agreement'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                children: [
                  Reveal(
                    child: TermsHero(
                      icon: Symbols.handshake_rounded,
                      title: 'Your rights, in plain language',
                      body: _artisan
                          ? 'How you get jobs, how you’re paid and what we expect. Read the key points, then agree below.'
                          : 'How bookings, payments and protection work. Read the key points, then agree below.',
                    ),
                  ),
                  if (points.isNotEmpty) SectionLabel('Key points', trailing: Text('${points.length}', style: dj(13, weight: 800, color: DJ.mute))),
                  for (final (i, p) in points.indexed)
                    Reveal(
                      index: i + 1,
                      child: TermsPoint(n: i + 1, icon: termsIcon(p['icon'] as String?), title: '${p['title'] ?? ''}', text: '${p['text'] ?? ''}'),
                    ),
                  if (docs.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in docs)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(10)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [Icon(Symbols.description_rounded, size: 15, color: DJ.mute), const SizedBox(width: 5), Text(d, style: dj(12, weight: 650, color: DJ.mute))],
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (languages.length > 1) ...[
                    SectionLabel('Language'),
                    TermsLanguages(languages: languages, value: languages.contains(language) ? language : languages.first, loading: switching, onChanged: onLanguage),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      child: !notTranslated
                          ? const SizedBox(width: double.infinity)
                          : Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(top: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(12)),
                              child: Text(
                                'The key points are shown in English for now. Your choice of ${TermsLanguages.label(language)} is saved with your agreement. If you need help, ask someone you trust to read them to you.',
                                style: dj(12.5, color: DJ.goldInk, height: 1.4, weight: 650),
                              ),
                            ),
                    ),
                  ],
                  SectionLabel(
                    'Your agreement',
                    trailing: Tap(
                      onTap: () => _all(!_ready),
                      child: Text(_ready ? 'Clear' : 'Agree to all', style: dj(13.5, weight: 800, color: DJ.teal)),
                    ),
                  ),
                  AgreeTile(label: 'I am 18 or older, and the details I gave are true.', value: adult, onChanged: onAdult, icon: Symbols.cake_rounded),
                  AgreeTile(label: 'I agree to the Terms of Use.', value: termsAccepted, onChanged: onTerms, icon: Symbols.gavel_rounded),
                  AgreeTile(label: 'I have read and agree to the Privacy Policy.', value: privacyAccepted, onChanged: onPrivacy, icon: Symbols.lock_rounded),
                  if (_artisan)
                    AgreeTile(label: 'I agree to my face and Ghana Card being checked to verify me.', value: biometric, onChanged: onBiometric, icon: Symbols.face_rounded),
                  AgreeTile(label: 'Send me occasional offers by SMS.', value: marketing, onChanged: onMarketing, optional: true, icon: Symbols.sms_rounded),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    child: error == null
                        ? const SizedBox(width: double.infinity)
                        : Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: DJ.redSoft, borderRadius: BorderRadius.circular(12)),
                            child: Text(error!, style: dj(13, color: DJ.red, height: 1.4)),
                          ),
                  ),
                  const SizedBox(height: 14),
                  Center(child: Text('Version ${data['version'] ?? ''}', style: djMono(11.5, color: DJ.faint))),
                ],
              ),
            ),
            FooterBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: done / _required.length),
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 5, color: DJ.teal, backgroundColor: DJ.sand),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text('$done of ${_required.length}', style: dj(12.5, weight: 750, color: _ready ? DJ.teal : DJ.mute)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DjButton(
                    _ready ? 'Agree and continue' : 'Tick the ${_required.length - done} left to continue',
                    icon: _ready ? Symbols.arrow_forward_rounded : null,
                    loading: saving,
                    onPressed: _ready ? onAccept : null,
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
