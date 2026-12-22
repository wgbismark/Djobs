import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart'
    show OnboardingProgress;

class PartnerCodeChoice {
  const PartnerCodeChoice.skip() : partnerCode = null;
  const PartnerCodeChoice.confirmed(this.partnerCode);

  final String? partnerCode;
}

class PartnerCodeScreen extends StatefulWidget {
  const PartnerCodeScreen({super.key});

  @override
  State<PartnerCodeScreen> createState() => _PartnerCodeScreenState();
}

class _PartnerCodeScreenState extends State<PartnerCodeScreen> {
  final _code = TextEditingController();
  Timer? _debounce;
  Timer? _cooldownTimer;
  Json? _partner;
  String? _error;
  String _lastAutomaticCheck = '';
  int _cooldownSeconds = 0;
  bool _checking = false;

  String _normalized(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  void _onCodeChanged(String value) {
    _debounce?.cancel();
    final normalized = _normalized(value);
    setState(() {
      _partner = null;
      _error = null;
    });
    if (normalized.length < 10 ||
        _checking ||
        _cooldownSeconds > 0 ||
        normalized == _lastAutomaticCheck) {
      return;
    }
    _lastAutomaticCheck = normalized;
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _checkCode(value);
    });
  }

  Future<void> _checkCode(String value) async {
    _debounce?.cancel();
    if (!mounted ||
        _checking ||
        _cooldownSeconds > 0 ||
        _normalized(value).length < 10) {
      return;
    }
    final normalized = _normalized(value);
    setState(() {
      _checking = true;
      _partner = null;
      _error = null;
    });
    try {
      final response = await context.read<DjobsApi>().checkPartnerCode(
        value.trim(),
      );
      if (!mounted || _normalized(_code.text) != normalized) return;
      final data = response['data'];
      final partner = data is Map ? Map<String, dynamic>.from(data) : null;
      setState(() {
        _partner = partner;
        if (partner == null) {
          _error = 'We could not read that partner manager. Please try again.';
        }
      });
    } on ApiException catch (e) {
      if (!mounted || _normalized(_code.text) != normalized) return;
      if (e.status == 429) {
        _startCooldown();
        setState(
          () => _error =
              'Too many tries. Please wait a minute before trying again.',
        );
      } else {
        setState(
          () => _error = e.fields['partner_code']?.firstOrNull ?? e.detailForUi,
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _cooldownSeconds--);
      if (_cooldownSeconds <= 0) timer.cancel();
    });
  }

  void _resetCode() {
    _debounce?.cancel();
    _code.clear();
    setState(() {
      _partner = null;
      _error = null;
      _lastAutomaticCheck = '';
    });
  }

  String _text(Object? value) => value == null ? '' : '$value'.trim();

  void _skip() {
    FocusScope.of(context).unfocus();
    Navigator.pop(context, const PartnerCodeChoice.skip());
  }

  void _confirm() {
    final code = _text(_partner?['account_code']);
    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      PartnerCodeChoice.confirmed(code.isEmpty ? _code.text.trim() : code),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cooldownTimer?.cancel();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _partner;
    final companyName = _text(data?['business_name']).isNotEmpty
        ? _text(data?['business_name'])
        : _text(data?['name']);
    final managerName = _text(data?['name']);
    final district = data?['district'];
    final districtName = district is Map
        ? _text(district['name'])
        : _text(district);
    final code = _text(data?['account_code']);
    final office = data?['office'];
    final officeAddress = office is Map ? _text(office['address']) : '';
    final officeHours = office is Map ? _text(office['hours']) : '';

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Partner manager',
              sub: 'Optional registration step',
              onBack: _checking ? null : () => Navigator.pop(context),
            ),
            const OnboardingProgress(step: 3),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                    children: [
                      Reveal(
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: DJ.accentSoft,
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: Icon(
                            Symbols.support_agent_rounded,
                            color: DJ.accent,
                            size: 28,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Reveal(
                        index: 1,
                        child: Text(
                          "Do you have a partner manager's code?",
                          style: djDisplay(27, height: 1.12),
                        ),
                      ),
                      const SizedBox(height: 9),
                      Reveal(
                        index: 2,
                        child: Text(
                          'If a D-JOBS partner manager gave you a code, enter it here and they will approve your account. You can skip this: D-JOBS will then link you to the partner manager closest to you.',
                          style: dj(14, color: DJ.mute, height: 1.5),
                        ),
                      ),
                      const SizedBox(height: 24),
                      DjField(
                        label: 'Partner manager code',
                        helper:
                            'Letters, numbers, spaces and dashes are accepted.',
                        child: DjInput(
                          controller: _code,
                          hint: 'GA-AMA-0001-5',
                          prefixIcon: Symbols.badge_rounded,
                          mono: true,
                          textCapitalization: TextCapitalization.characters,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [],
                          onChanged: _onCodeChanged,
                          onSubmitted: (value) => _checkCode(value),
                          error: _error,
                          suffix: _checking
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      DjButton(
                        _cooldownSeconds > 0
                            ? 'Try again in ${_cooldownSeconds}s'
                            : 'Check code',
                        loading: _checking,
                        variant: BtnVariant.secondary,
                        icon: Symbols.search_rounded,
                        onPressed:
                            _checking ||
                                _cooldownSeconds > 0 ||
                                _normalized(_code.text).length < 10
                            ? null
                            : () => _checkCode(_code.text),
                      ),
                      if (data != null) ...[
                        const SizedBox(height: 22),
                        Reveal(
                          index: 3,
                          child: _PartnerDetailsCard(
                            businessName: companyName.isEmpty
                                ? 'Partner manager'
                                : companyName,
                            managerName: managerName,
                            districtName: districtName,
                            code: code,
                            officeAddress: officeAddress,
                            officeHours: officeHours,
                          ),
                        ),
                        const SizedBox(height: 14),
                        DjButton(
                          'Yes, this is my partner manager',
                          icon: Symbols.check_circle_rounded,
                          onPressed: _confirm,
                        ),
                        const SizedBox(height: 8),
                        DjButton(
                          'Enter another code',
                          variant: BtnVariant.secondary,
                          onPressed: _resetCode,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            FooterBar(
              child: DjButton(
                'Skip',
                variant: BtnVariant.ghost,
                icon: Symbols.skip_next_rounded,
                onPressed: _skip,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartnerDetailsCard extends StatelessWidget {
  const _PartnerDetailsCard({
    required this.businessName,
    required this.managerName,
    required this.districtName,
    required this.code,
    required this.officeAddress,
    required this.officeHours,
  });

  final String businessName, managerName, districtName, code;
  final String officeAddress, officeHours;

  @override
  Widget build(BuildContext context) {
    final locationCode = [
      districtName,
      if (code.isNotEmpty) code,
    ].where((part) => part.isNotEmpty).join(' · ');

    return Container(
      decoration: BoxDecoration(
        color: DJ.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: DJ.line),
        boxShadow: DJ.liftSm(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: DJ.brandNavy,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Symbols.apartment_rounded, color: DJ.gold),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PARTNER MANAGER FOUND',
                        style: dj(
                          10.5,
                          weight: 800,
                          color: DJ.gold,
                          spacing: .08,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        businessName,
                        style: dj(
                          17,
                          weight: 800,
                          color: DJ.cream,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (managerName.isNotEmpty)
                  _DetailRow(
                    icon: Symbols.person_rounded,
                    label: 'Partner manager',
                    value: managerName,
                  ),
                if (locationCode.isNotEmpty)
                  _DetailRow(
                    icon: Symbols.location_on_rounded,
                    label: 'District · code',
                    value: locationCode,
                  ),
                if (officeAddress.isNotEmpty)
                  _DetailRow(
                    icon: Symbols.location_city_rounded,
                    label: 'Office',
                    value: officeAddress,
                  ),
                if (officeHours.isNotEmpty)
                  _DetailRow(
                    icon: Symbols.schedule_rounded,
                    label: 'Office hours',
                    value: officeHours,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: DJ.teal),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: dj(11, weight: 650, color: DJ.mute)),
              const SizedBox(height: 2),
              Text(value, style: dj(13.5, weight: 650, height: 1.35)),
            ],
          ),
        ),
      ],
    ),
  );
}
