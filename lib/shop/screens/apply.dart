import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/plan_card.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';
import 'package:djobs/shop/state/shop_store.dart';

/// Apply to sell (API: POST /shops/documents, then POST /shops).
class ApplyScreen extends StatefulWidget {
  const ApplyScreen({super.key});
  @override
  State<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends State<ApplyScreen> {
  static const _titles = ['Your shop', 'Prove it’s yours', 'Where we pay you', 'Pick a plan'];
  static const _subs = [
    'This is what artisans see when they search.',
    'Two people at D-JOBS check these before you can sell.',
    'Sales are sent here at 09:00 and 14:00 every day.',
    'Billed monthly once you’re verified. You can change it later.',
  ];
  /// Greater Accra districts and their codes, as the server knows them.
  static const _districts = {
    'Ablekuma Central': 'GA-ABC', 'Ablekuma North': 'GA-ABN', 'Ablekuma West': 'GA-ABW', 'Accra Metropolitan': 'GA-AMA',
    'Ada East': 'GA-ADE', 'Ada West': 'GA-ADW', 'Adentan': 'GA-ADN', 'Ashaiman': 'GA-ASH', 'Ayawaso Central': 'GA-AYC',
    'Ayawaso East': 'GA-AYE', 'Ayawaso North': 'GA-AYN', 'Ayawaso West': 'GA-AYW', 'Ga Central': 'GA-GCM', 'Ga East': 'GA-GEM',
    'Ga North': 'GA-GNM', 'Ga South': 'GA-GSM', 'Ga West': 'GA-GWM', 'Korle-Klottey': 'GA-KKM', 'Kpone-Katamanso': 'GA-KKT',
    'Krowor': 'GA-KRW', 'La Dade-Kotopon': 'GA-LDK', 'La Nkwantanang-Madina': 'GA-LNM', 'Ledzokuku': 'GA-LDZ',
    'Ningo-Prampram': 'GA-NPD', 'Okaikwei North': 'GA-OKN', 'Shai-Osudoku': 'GA-SOD', 'Tema Metropolitan': 'GA-TMA',
    'Tema West': 'GA-TMW', 'Weija-Gbawe': 'GA-WGM',
  };

  late final ShopProfile _p = context.read<ShopStore>().profile;
  late final _name = TextEditingController(text: _p.name);
  late final _addr = TextEditingController(text: _p.address);
  late final _reg = TextEditingController(text: _p.regNo);
  late final _card = TextEditingController(text: _p.ghanaCard);
  late final _momo = TextEditingController(text: _p.momo);
  /// The three document photos: id → (file name, bytes).
  final _docs = <String, (String, List<int>)>{};
  bool _sending = false;
  String? _sendError;
  int _step = 0;
  bool _forward = true;

  bool get _ok => switch (_step) {
    0 => _name.text.trim().length >= 3 && _addr.text.trim().length >= 5,
    1 => _reg.text.trim().length >= 4 && RegExp(r'^GHA-\d{9}-\d$').hasMatch(_card.text.trim().toUpperCase()) && _docs.length == 3,
    2 => RegExp(r'^0\d{9}$').hasMatch(_momo.text.replaceAll(RegExp(r'\D'), '')),
    _ => true,
  };

  @override
  void dispose() {
    for (final c in [_name, _addr, _reg, _card, _momo]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(int d) {
    FocusScope.of(context).unfocus();
    final store = context.read<ShopStore>();
    _p
      ..name = _name.text.trim()
      ..address = _addr.text.trim()
      ..regNo = _reg.text.trim()
      ..ghanaCard = _card.text.trim().toUpperCase()
      ..momo = _momo.text.trim();
    if (_step + d < 0) return store.signOut();
    if (_step + d > 3) {
      _send();
      return;
    }
    setState(() {
      _forward = d > 0;
      _step += d;
    });
  }

  @override
  Widget build(BuildContext context) {
    final still = calm(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _go(-1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              TopBar(
                onBack: () => _go(-1),
                trailing: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text('${_step + 1} of 4', style: dj(13.5, weight: 700, color: DJ.mute)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: (_step + 1) / 4),
                    duration: Duration(milliseconds: still ? 0 : 520),
                    curve: DJ.sheetCurve,
                    builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 6, backgroundColor: DJ.sand, color: DJ.teal),
                  ),
                ),
              ),
              Expanded(
                child: ClipRect(
                  // Steps slide the way you're going.
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: still ? 0 : 420),
                    transitionBuilder: (c, a) {
                      final incoming = c.key == ValueKey(_step);
                      final x = (_forward ? 1.0 : -1.0) * (incoming ? .35 : -.35);
                      return FadeTransition(
                        opacity: CurvedAnimation(parent: a, curve: const Interval(.3, 1)),
                        child: SlideTransition(
                          position: Tween(begin: Offset(x, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: DJ.sheetCurve)),
                          child: c,
                        ),
                      );
                    },
                    child: ListView(
                      key: ValueKey(_step),
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 30),
                      children: [
                        Text(_titles[_step], style: djDisplay(30)),
                        const SizedBox(height: 8),
                        Text(_subs[_step], style: dj(15.5, color: DJ.mute, height: 1.5)),
                        const SizedBox(height: 24),
                        ...switch (_step) {
                          0 => _shop(),
                          1 => _proof(),
                          2 => _wallet(),
                          _ => _plans(),
                        },
                      ],
                    ),
                  ),
                ),
              ),
              FooterBar(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      child: _sendError == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_sendError!, style: dj(13, color: DJ.red, height: 1.4))),
                    ),
                    DjButton(
                      _step == 3 ? (_sending ? 'Sending your documents…' : 'Send my application') : 'Continue',
                      variant: _step == 3 ? BtnVariant.gold : BtnVariant.primary,
                      loading: _sending,
                      onPressed: _ok && !_sending ? () => _go(1) : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _refresh(String _) => setState(() {});

  /// Signed in to D-JOBS: upload the three documents, then apply for real, so the
  /// back office Marketplace sees it. Otherwise (demo shop) just move on.
  Future<void> _send() async {
    final store = context.read<ShopStore>();
    final account = context.read<AccountStore>();
    final api = context.read<DjobsApi>();
    if (account.user == null) return store.submit();
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      final ids = <String>[];
      for (final (id, kind) in const [('reg', 'business_registration'), ('card', 'owner_ghana_card'), ('front', 'shopfront')]) {
        final doc = _docs[id]!;
        final r = await api.uploadShopDocument(kind, ApiFile('file', doc.$1, doc.$2));
        ids.add('${(r['document'] as Json)['id']}');
      }
      final r = await api.applyShop({
        'name': _p.name,
        'category': _p.category,
        'district': _districts[_p.district] ?? 'GA-AMA',
        'address': _p.address,
        'business_reg_no': _p.regNo,
        'owner_ghana_card': _p.ghanaCard,
        'momo': {
          'network': switch (_p.network) {
            'Telecel Cash' => 'telecel',
            'AirtelTigo Money' => 'airteltigo',
            _ => 'mtn',
          },
          'number': _p.momo.replaceAll(RegExp(r'\D'), ''),
        },
        'plan': _p.plan == ShopPlan.pro ? 'pro' : 'starter',
        'documents': ids,
      });
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      store.adopt(account.user!, (r['data'] as Json?) ?? r, const []);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _sendError = e.fields.isEmpty ? e.message : e.fields.values.expand((v) => v).join('\n'));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  List<Widget> _shop() => [
    DjField(
      label: 'Shop name',
      child: DjInput(controller: _name, hint: 'As on your business registration', textCapitalization: TextCapitalization.words, onChanged: _refresh),
    ),
    DjField(
      label: 'What do you sell most?',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in shopCategories.entries)
            DjChip(e.value.$1, icon: e.value.$2, active: _p.category == e.key, onTap: () => setState(() => _p.category = e.key)),
        ],
      ),
    ),
    DjField(
      label: 'District',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final d in _districts.keys) DjChip(d, active: _p.district == d, onTap: () => setState(() => _p.district = d))],
      ),
    ),
    DjField(
      label: 'Where is it?',
      child: DjInput(controller: _addr, hint: 'Street, landmark', prefixIcon: Symbols.location_on_rounded, onChanged: _refresh),
    ),
  ];

  List<Widget> _proof() => [
    DjField(
      label: 'Business registration number',
      child: DjInput(
        controller: _reg,
        hint: 'BN-000000-2026',
        mono: true,
        textCapitalization: TextCapitalization.characters,
        onChanged: _refresh,
      ),
    ),
    DjField(
      label: 'Owner’s Ghana Card',
      helper: 'Format GHA-123456789-0.',
      child: DjInput(
        controller: _card,
        hint: 'GHA-123456789-0',
        mono: true,
        textCapitalization: TextCapitalization.characters,
        onChanged: _refresh,
      ),
    ),
    for (final (id, icon, label) in const [
      ('reg', Symbols.description_rounded, 'Business registration'),
      ('card', Symbols.badge_rounded, 'Owner’s Ghana Card'),
      ('front', Symbols.storefront_rounded, 'Photo of your shopfront'),
    ])
      _DocTile(icon: icon, label: label, demo: context.read<AccountStore>().user == null, photo: _docs[id]?.$2, onPicked: (name, bytes) => setState(() => _docs[id] = (name, bytes))),
  ];

  List<Widget> _wallet() => [
    DjField(
      label: 'Network',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final n in const ['MTN MoMo', 'Telecel Cash', 'AirtelTigo Money'])
            DjChip(n, active: _p.network == n, onTap: () => setState(() => _p.network = n)),
        ],
      ),
    ),
    DjField(
      label: 'Wallet number',
      helper: 'Use a wallet in the owner’s name.',
      child: DjInput(
        controller: _momo,
        hint: '024 123 4567',
        keyboardType: TextInputType.phone,
        prefixIcon: Symbols.account_balance_wallet_rounded,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]'))],
        onChanged: _refresh,
      ),
    ),
  ];

  List<Widget> _plans() => [
    for (final pl in ShopPlan.values)
      PlanCard(title: pl.label, fee: pl.fee, benefits: pl.benefits, selected: _p.plan == pl, onTap: () => setState(() => _p.plan = pl)),
  ];
}

/// A document photo: camera or gallery; shows the picture once taken.
class _DocTile extends StatefulWidget {
  const _DocTile({required this.icon, required this.label, required this.photo, required this.onPicked, this.demo = false});

  /// The demo shop (not signed in to D-JOBS) uploads nothing.
  final bool demo;
  final IconData icon;
  final String label;
  final List<int>? photo;
  final void Function(String name, List<int> bytes) onPicked;
  bool get done => photo != null;
  @override
  State<_DocTile> createState() => _DocTileState();
}

class _DocTileState extends State<_DocTile> {
  bool _busy = false;

  Future<void> _add() async {
    if (_busy) return;
    dropFocus();
    if (widget.demo) {
      setState(() => _busy = true);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
      setState(() => _busy = false);
      HapticFeedback.mediumImpact();
      return widget.onPicked('demo.jpg', const []);
    }
    final source = await showDjSheet<ImageSource>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.label, style: djDisplay(22)),
          const SizedBox(height: 14),
          DjButton('Take a photo', icon: Symbols.photo_camera_rounded, onPressed: () => Navigator.pop(ctx, ImageSource.camera)),
          const SizedBox(height: 8),
          DjButton('Choose from gallery', icon: Symbols.photo_library_rounded, variant: BtnVariant.secondary, onPressed: () => Navigator.pop(ctx, ImageSource.gallery)),
        ],
      ),
    );
    if (source == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 1800, imageQuality: 80);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      final choice = await previewPhoto(
        context,
        bytes,
        title: 'Use this photo?',
        hint: 'Make sure all the writing is clear and nothing is cut off.',
        again: source == ImageSource.camera ? 'Take another' : 'Choose another',
      );
      if (!mounted || choice == null) return;
      if (choice == PhotoChoice.again) {
        setState(() => _busy = false);
        return await _add();
      }
      HapticFeedback.mediumImpact();
      widget.onPicked(x.name.isEmpty ? 'document.jpg' : x.name, bytes);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Tap(
      onTap: _add,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: widget.done ? DJ.tealSoft : DJ.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: widget.done ? DJ.teal : DJ.line, width: 1.5),
        ),
        child: Row(
          children: [
            widget.photo != null && widget.photo!.isNotEmpty
                ? GestureDetector(
                    onTap: () => viewPhoto(context, MemoryImage(Uint8List.fromList(widget.photo!)), title: widget.label, canRemove: false),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(Uint8List.fromList(widget.photo!), width: 40, height: 40, fit: BoxFit.cover),
                    ),
                  )

                : IconTile(widget.icon, bg: DJ.sand, fg: DJ.mute),
            const SizedBox(width: 12),
            Expanded(child: Text(widget.label, style: dj(15, weight: 700))),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: _busy
                  ? Spinner(key: const ValueKey('busy'), size: 20, color: DJ.teal)
                  : Icon(
                      widget.done ? Symbols.check_circle_rounded : Symbols.add_a_photo_rounded,
                      key: ValueKey(widget.done),
                      fill: widget.done ? 1 : 0,
                      color: widget.done ? DJ.teal : DJ.mute,
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}
