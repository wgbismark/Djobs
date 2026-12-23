import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/account/account_tools.dart';
import 'package:djobs/customer/screens/account/my_payments_screen.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/auth/ghana_phone.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/onboarding/add_address_screen.dart';
import 'package:djobs/customer/screens/hires/hires_screen.dart';
import 'package:djobs/customer/screens/business/business_hub_screen.dart';
import 'package:djobs/core/payments/payment_settings_screen.dart';
import 'package:djobs/core/auth/profile_photo.dart';

typedef _Item = (IconData, String, VoidCallback);

class AccountScreen extends StatelessWidget {
  AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final u = auth.user;
    if (u == null) return const SizedBox.shrink();
    final bookings = <_Item>[
      (
        Symbols.home_pin_rounded,
        'Saved addresses',
        () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => AddAddressScreen())),
      ),
      (
        Symbols.work_outline_rounded,
        'Hire a worker',
        () => djPush(context, const HiresScreen()),
      ),
      (
        Symbols.business_center_rounded,
        'Business shifts',
        () => djPush(context, const BusinessHubScreen()),
      ),
    ];
    final money = <_Item>[
      (
        Symbols.account_balance_wallet_rounded,
        'Payment methods & refunds',
        () => djPush(context, const PaymentSettingsScreen(artisan: false)),
      ),
      (
        Symbols.receipt_long_rounded,
        'My payments',
        () => djPush(context, const MyPaymentsScreen()),
      ),
    ];
    final support = <_Item>[
      (
        Symbols.support_agent_rounded,
        'Help & support',
        () => djPush(context, const HelpScreen(artisan: false)),
      ),
      (
        Symbols.flag_rounded,
        'Problems I reported',
        () => djPush(context, const CaseListScreen(side: CaseSide.customer)),
      ),
      (
        Symbols.policy_rounded,
        'Cancellation & call-out policy',
        () => _policy(context),
      ),
    ];
    final account = <_Item>[
      (
        Symbols.group_rounded,
        'Use D-JOBS as someone else',
        () => context.read<RoleStore>().clear(),
      ),
      if (context.read<AccountStore>().user != null)
        (
          Symbols.no_accounts_rounded,
          'Close my account',
          () => djPush(
            context,
            CloseAccountScreen(
              onClosed: () => context.read<AuthStore>().signOut(),
            ),
          ),
        ),
    ];
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          TopBar(title: 'Account'),
          Expanded(
            child: RefreshIndicator(
              color: DJ.teal,
              onRefresh: () => refreshCustomer(context),
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = box.maxWidth > 600
                      ? (box.maxWidth - 560) / 2
                      : 18.0;
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(side, 4, side, 120),
                    children: [
                      CustomerProfilePhotoCard(
                        details: _Details(
                          name: u.name,
                          email: u.email,
                          phone: u.phone.isEmpty
                              ? null
                              : GhanaPhone.format(u.phone),
                        ),
                      ),
                      if (u.phone.isEmpty) ...[
                        const SizedBox(height: 10),
                        DjCard(
                          color: DJ.goldSoft,
                          border: Colors.transparent,
                          padding: const EdgeInsets.all(14),
                          onTap: () => _addPhone(context),
                          child: Row(
                            children: [
                              Icon(
                                Symbols.phone_iphone_rounded,
                                color: DJ.goldInk,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Add your MoMo number to pay for bookings',
                                  style: dj(14, weight: 700, color: DJ.goldInk),
                                ),
                              ),
                              Icon(
                                Symbols.chevron_right_rounded,
                                color: DJ.goldInk,
                              ),
                            ],
                          ),
                        ),
                      ],
                      _Section('Bookings and work', bookings),
                      _Section('Money', money),
                      _Section('Help', support),
                      const SizedBox(height: 20),
                      const AppearancePicker(),
                      _Section('Account', account),
                      const SizedBox(height: 16),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: DJ.red,
                          minimumSize: const Size.fromHeight(52),
                        ),
                        icon: const Icon(Symbols.logout_rounded),
                        label: Text(
                          'Sign out',
                          style: dj(15, weight: 700, color: DJ.red),
                        ),
                        onPressed: () {
                          context.read<JobStore>().reset();
                          context.read<AuthStore>().signOut();
                        },
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          storeBuild ? 'D-JOBS Customer' : 'D-JOBS Customer · v0.1 demo',
                          style: dj(12, color: DJ.faint),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _policy(BuildContext context) {
    showDjSheet(
      context,
      builder: (ctx) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cancellation & call-out policy', style: dj(20, weight: 800)),
            SizedBox(height: 8),
            Text(
              'If you cancel after your artisan has set off, a call-out fee is paid to them from escrow. The rest is refunded to your MoMo.',
              style: dj(14.5, color: DJ.mute, height: 1.5),
            ),
            SizedBox(height: 14),
            DjCard(
              child: Column(
                children: [
                  MoneyRow('Before they set off', 'Full refund'),
                  MoneyRow(
                    'On the way',
                    'Transport (ride fare or ${cedi(calloutDefaultTransport)})',
                  ),
                  MoneyRow(
                    'Arrived / inspecting',
                    'Transport + ${cedi(calloutInconvenience)}',
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            DjButton('Got it', onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
  }

  void _addPhone(BuildContext context) {
    final c = TextEditingController();
    showDjSheet(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your MoMo number', style: dj(20, weight: 800)),
              SizedBox(height: 6),
              Text(
                'We’ll send payment prompts to this number.',
                style: dj(14.5, color: DJ.mute),
              ),
              SizedBox(height: 16),
              DjInput(
                controller: c,
                hint: '024 412 7788',
                keyboardType: TextInputType.phone,
                prefixIcon: Symbols.call_rounded,
                onChanged: (_) => set(() {}),
              ),
              SizedBox(height: 16),
              DjButton(
                'Save number',
                onPressed: c.text.replaceAll(RegExp(r'\D'), '').length >= 9
                    ? () {
                        ctx.read<AuthStore>().updatePhone(c.text.trim());
                        Navigator.pop(ctx);
                      }
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.name, required this.email, this.phone});

  final String name;
  final String email;
  final String? phone;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: djDisplay(20, weight: 800),
            ),
          ),
          IconButton(
            tooltip: 'Edit name',
            icon: Icon(Symbols.edit_rounded, size: 20, color: DJ.teal),
            onPressed: () => editCustomerName(context),
          ),
        ],
      ),
      if (email.isNotEmpty)
        Text(
          email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: dj(13, color: DJ.mute),
        ),
      if (phone != null) Text(phone!, style: dj(13, color: DJ.mute)),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.items);

  final String title;
  final List<_Item> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Semantics(
          header: true,
          child: Text(title, style: dj(13, weight: 750, color: DJ.mute)),
        ),
      ),
      DjCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 62, color: DJ.line),
              Semantics(
                button: true,
                child: Tap(
                  onTap: items[i].$3,
                  child: Container(
                    color: Colors.transparent,
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: DJ.teal.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(items[i].$1, size: 20, color: DJ.teal),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(items[i].$2, style: dj(14.5, weight: 650)),
                        ),
                        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

/// System / Light / Dark segmented control with a sliding thumb.
class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ThemeStore>();
    const modes = [
      (ThemeMode.system, Symbols.contrast_rounded, 'System'),
      (ThemeMode.light, Symbols.light_mode_rounded, 'Light'),
      (ThemeMode.dark, Symbols.dark_mode_rounded, 'Dark'),
    ];
    final idx = modes.indexWhere((m) => m.$1 == store.mode);
    final still = MediaQuery.disableAnimationsOf(context);

    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: DJ.sand,
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / modes.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: Duration(milliseconds: still ? 0 : 260),
                curve: Curves.easeOutCubic,
                left: w * idx,
                top: 0,
                bottom: 0,
                width: w,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: DJ.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final m in modes)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: store.mode == m.$1,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.read<ThemeStore>().set(m.$1),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                children: [
                                  Icon(
                                    m.$2,
                                    size: 18,
                                    color: store.mode == m.$1
                                        ? DJ.navy
                                        : DJ.mute,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    m.$3,
                                    style: dj(
                                      13.5,
                                      weight: 700,
                                      color: store.mode == m.$1
                                          ? DJ.navy
                                          : DJ.mute,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A full name (first and last) is required: [required] keeps the sheet open until it's given.
bool fullName(String n) => n.trim().length >= 2;

Future<void> editCustomerName(
  BuildContext context, {
  bool required = false,
}) async {
  final auth = context.read<AuthStore>();
  final ctl = TextEditingController(
    text: auth.user?.name == 'D-JOBS customer' ? '' : auth.user?.name ?? '',
  );
  final saved = await showDjSheet<String>(
    context,
    dismissible: !required,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your name', style: djDisplay(24)),
            const SizedBox(height: 6),
            Text(
              required
                  ? 'Please add your name. This is how artisans see you.'
                  : 'This is how artisans see you.',
              style: dj(14, color: DJ.mute),
            ),
            const SizedBox(height: 16),
            DjInput(
              controller: ctl,
              hint: 'Your name',
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              onChanged: (_) => set(() {}),
            ),
            const SizedBox(height: 16),
            DjButton(
              'Save',
              onPressed: fullName(ctl.text)
                  ? () => Navigator.pop(ctx, ctl.text.trim())
                  : null,
            ),
          ],
        ),
      ),
    ),
  );
  if (saved == null || !context.mounted) return;
  await context.read<AccountStore>().saveName(saved);
  auth.rename(saved);
}
