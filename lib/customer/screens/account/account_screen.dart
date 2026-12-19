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

class AccountScreen extends StatelessWidget {
  AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final u = auth.user;
    if (u == null) return SizedBox.shrink();
    final items = <(IconData, String, VoidCallback?)>[
      (Symbols.home_pin_rounded, 'Saved addresses', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddAddressScreen()))),
      (Symbols.work_outline_rounded, 'Hire a worker', () => djPush(context, const HiresScreen())),
      (Symbols.business_center_rounded, 'Business shifts', () => djPush(context, const BusinessHubScreen())),
      (Symbols.account_balance_wallet_rounded, 'Payment methods & refunds', () => djPush(context, const PaymentSettingsScreen(artisan: false))),
      (Symbols.flag_rounded, 'Problems I reported', () => djPush(context, const CaseListScreen(side: CaseSide.customer))),
      (Symbols.receipt_long_rounded, 'My payments', () => djPush(context, const MyPaymentsScreen())),
      (Symbols.policy_rounded, 'Cancellation & call-out policy', () => _policy(context)),
      (Symbols.support_agent_rounded, 'Help & support', () => djPush(context, const HelpScreen(artisan: false))),
      if (context.read<AccountStore>().user != null)
        (Symbols.no_accounts_rounded, 'Close my account', () => djPush(context, CloseAccountScreen(onClosed: () => context.read<AuthStore>().signOut()))),
    ];
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          TopBar(title: 'Account'),
          Expanded(
            child: RefreshIndicator(color: DJ.teal,  onRefresh: () => refreshCustomer(context), child: ListView(
physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 0, 20, 120),
              children: [
                DjCard(
                  child: Row(
                    children: [
                      PersonAvatar(id: 'customer', initials: u.initials, tone: DJ.gold, size: 52),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(child: Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(16, weight: 750))),
                                SizedBox(width: 6),
                                Tap(
                                  onTap: () => _editName(context),
                                  child: Padding(padding: EdgeInsets.all(4), child: Icon(Symbols.edit_rounded, size: 18, color: DJ.teal)),
                                ),
                              ],
                            ),
                            Text(u.email, style: dj(13, color: DJ.mute)),
                            if (u.phone.isNotEmpty) Text(GhanaPhone.format(u.phone), style: dj(13, color: DJ.mute)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (u.phone.isEmpty) ...[
                  SizedBox(height: 12),
                  DjCard(
                    color: DJ.goldSoft,
                    border: Colors.transparent,
                    onTap: () => _addPhone(context),
                    child: Row(
                      children: [
                        Icon(Symbols.phone_iphone_rounded, color: DJ.goldDeep),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text('Add your MoMo number to pay for bookings', style: dj(14, weight: 650, color: Color(0xFF5A400C))),
                        ),
                        Icon(Symbols.chevron_right_rounded, color: DJ.goldDeep),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: 16),
                AppearancePicker(),
                SizedBox(height: 8),
                for (final it in items)
                  Tap(
                    onTap: it.$3,
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: DJ.line)),
                      ),
                      child: Row(
                        children: [
                          Icon(it.$1, color: DJ.teal),
                          SizedBox(width: 14),
                          Expanded(child: Text(it.$2, style: dj(15, weight: 600))),
                          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                        ],
                      ),
                    ),
                  ),
                Tap(
                  onTap: () => context.read<RoleStore>().clear(),
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: DJ.line)),
                    ),
                    child: Row(
                      children: [
                        Icon(Symbols.group_rounded, color: DJ.goldDeep),
                        SizedBox(width: 14),
                        Expanded(child: Text('Use D-JOBS as someone else', style: dj(15, weight: 600))),
                        Icon(Symbols.swap_horiz_rounded, color: DJ.faint),
                      ],
                    ),
                  ),
                ),
                Tap(
                  onTap: () {
                    context.read<JobStore>().reset();
                    context.read<AuthStore>().signOut();
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                    child: Row(
                      children: [
                        Icon(Symbols.logout_rounded, color: DJ.red),
                        SizedBox(width: 14),
                        Expanded(
                          child: Text('Sign out', style: dj(15, weight: 600, color: DJ.red)),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 20),
                Center(
                  child: Text('D-JOBS Customer · v0.1 demo', style: dj(12, color: DJ.faint)),
                ),
              ],
            )),
          ),
        ],
      ),
    );
  }



  void _policy(BuildContext context) {
    showDjSheet(
      context,
      builder: (ctx) => Column(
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
                MoneyRow('On the way', 'Transport (ride fare or ${cedi(calloutDefaultTransport)})'),
                MoneyRow('Arrived / inspecting', 'Transport + ${cedi(calloutInconvenience)}'),
              ],
            ),
          ),
          SizedBox(height: 20),
          DjButton('Got it', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  void _addPhone(BuildContext context) {
    final c = TextEditingController();
    showDjSheet(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your MoMo number', style: dj(20, weight: 800)),
            SizedBox(height: 6),
            Text('We’ll send payment prompts to this number.', style: dj(14.5, color: DJ.mute)),
            SizedBox(height: 16),
            DjInput(controller: c, hint: '024 412 7788', keyboardType: TextInputType.phone, prefixIcon: Symbols.call_rounded, onChanged: (_) => set(() {})),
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
    );
  }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text('APPEARANCE', style: dj(12.5, weight: 750, color: DJ.mute, spacing: .08)),
        ),
        Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(16)),
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth / modes.length;
              return Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutBack,
                    left: w * idx,
                    top: 0,
                    bottom: 0,
                    width: w,
                    child: Container(
                      decoration: BoxDecoration(
                        color: DJ.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: DJ.isDark ? .4 : .08),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final m in modes)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.read<ThemeStore>().set(m.$1),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(m.$2, size: 18, fill: store.mode == m.$1 ? 1 : 0, color: store.mode == m.$1 ? DJ.navy : DJ.mute),
                                const SizedBox(width: 6),
                                Text(
                                  m.$3,
                                  style: dj(13.5, weight: store.mode == m.$1 ? 750 : 600, color: store.mode == m.$1 ? DJ.navy : DJ.mute),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Change the name shown in the app. The API has no customer name to update yet,
/// so it is kept on this phone.
Future<void> _editName(BuildContext context) => editCustomerName(context);

/// A full name (first and last) is required: [required] keeps the sheet open until it's given.
bool fullName(String n) => n.trim().length >= 2;

Future<void> editCustomerName(BuildContext context, {bool required = false}) async {
  final auth = context.read<AuthStore>();
  final ctl = TextEditingController(text: auth.user?.name == 'D-JOBS customer' ? '' : auth.user?.name ?? '');
  final saved = await showDjSheet<String>(
    context,
    dismissible: !required,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your name', style: djDisplay(24)),
          const SizedBox(height: 6),
          Text(required ? 'Please add your name. This is how artisans see you.' : 'This is how artisans see you.', style: dj(14, color: DJ.mute)),
          const SizedBox(height: 16),
          DjInput(controller: ctl, hint: 'Your name', textCapitalization: TextCapitalization.words, autofillHints: const [AutofillHints.name], onChanged: (_) => set(() {})),
          const SizedBox(height: 16),
          DjButton('Save', onPressed: fullName(ctl.text) ? () => Navigator.pop(ctx, ctl.text.trim()) : null),
        ],
      ),
    ),
  );
  if (saved == null || !context.mounted) return;
  await context.read<AccountStore>().saveName(saved);
  auth.rename(saved);
}
