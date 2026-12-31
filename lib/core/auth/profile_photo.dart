import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';

const _maxPhotoBytes = 5 * 1024 * 1024;

String _photoApiError(ApiException error) => error.status == 429
    ? 'Too many tries. Wait a minute and try again.'
    : error.fields['photo']?.firstOrNull ?? error.detailForUi;

String _photoPickerError(PlatformException error) =>
    error.code.contains('access_denied')
    ? 'Access is off. Allow it for D-JOBS in your phone settings.'
    : 'Could not open the camera or gallery. Try again.';

/// Picks a photo, then shows it full screen: "Use this photo?" or take another.
/// Null when the person backs out (nothing is sent).
Future<ApiFile?> _pickConfirmed(BuildContext context, ImageSource source) async {
  while (true) {
    final photo = await _pickPhoto(source);
    if (photo == null || !context.mounted) return null;
    final choice = await previewPhoto(
      context,
      Uint8List.fromList(photo.bytes),
      title: 'Use this profile photo?',
      hint: 'Your face, clear and in good light. Customers see this photo.',
      again: source == ImageSource.camera ? 'Take another' : 'Choose another',
    );
    if (choice == PhotoChoice.use) return photo;
    if (choice == null || !context.mounted) return null;
  }
}

Future<ApiFile?> _pickPhoto(ImageSource source) async {
  final photo = await ImagePicker().pickImage(
    source: source,
    preferredCameraDevice: CameraDevice.front,
    imageQuality: 82,
    maxWidth: 1600,
    maxHeight: 1600,
  );
  if (photo == null) return null;
  try {
    return ApiFile('photo', photo.name, await photo.readAsBytes());
  } finally {
    if (source == ImageSource.camera) {
      final temporary = File(photo.path);
      if (await temporary.exists()) await temporary.delete();
    }
  }
}

class CustomerProfilePhotoCard extends StatefulWidget {
  const CustomerProfilePhotoCard({super.key, this.details});

  final Widget? details;

  @override
  State<CustomerProfilePhotoCard> createState() =>
      _CustomerProfilePhotoCardState();
}

class _CustomerProfilePhotoCardState extends State<CustomerProfilePhotoCard> {
  bool _busy = false;
  String? _error;

  Future<void> _pickAndUpload({required bool hasPhoto}) async {
    dropFocus();
    final action = await showDjSheet<String>(
      context,
      builder: (sheetContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Profile picture', style: djDisplay(21, weight: 800)),
            const SizedBox(height: 4),
            Text('JPEG or PNG, up to 5 MB.', style: dj(13.5, color: DJ.mute)),
            const SizedBox(height: 16),
            DjButton(
              'Take photo',
              icon: Symbols.camera_alt_rounded,
              onPressed: () => Navigator.pop(sheetContext, 'camera'),
            ),
            const SizedBox(height: 8),
            DjButton(
              'Choose from gallery',
              variant: BtnVariant.secondary,
              icon: Symbols.photo_library_rounded,
              onPressed: () => Navigator.pop(sheetContext, 'gallery'),
            ),
            if (hasPhoto) ...[
              const SizedBox(height: 8),
              DjButton(
                'See whole picture',
                variant: BtnVariant.ghost,
                icon: Symbols.zoom_out_map_rounded,
                onPressed: () => Navigator.pop(sheetContext, 'view'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: DJ.red,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Symbols.delete_outline_rounded),
                label: const Text('Remove picture'),
                onPressed: () => Navigator.pop(sheetContext, 'remove'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'view') {
      final url = context.read<AccountStore>().user?['photo_url'] as String?;
      if (url != null && url.isNotEmpty) {
        await viewPhoto(context, NetworkImage(url), title: 'Profile picture', canRemove: false);
      }
      return;
    }
    if (action == 'remove') {
      await _remove();
    } else {
      await _upload(
        action == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
    }
  }

  Future<void> _upload(ImageSource source) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photo = await _pickConfirmed(context, source);
      if (photo == null) return;
      if (photo.bytes.length > _maxPhotoBytes) {
        if (mounted) {
          setState(() => _error = 'The photo must be 5 MB or smaller.');
        }
        return;
      }
      if (!mounted) return;
      final response = await context.read<DjobsApi>().uploadMyPhoto(photo);
      if (!mounted) return;
      _apply(response);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _photoApiError(e));
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = _photoPickerError(e));
    } on FileSystemException {
      if (mounted) {
        setState(
          () => _error = 'Could not read the selected photo. Choose it again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _apply(Map<String, dynamic> response) {
    final data = response['data'] is Map
        ? Map<String, dynamic>.from(response['data'] as Map)
        : response;
    final account = context.read<AccountStore>();
    if (account.user == null) return;
    account.user = {
      ...account.user!,
      'photo_url': data['photo_url'],
      'photo_change': data['photo_change'],
    };
    account.notify();
  }

  Future<void> _remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove your picture?'),
        content: const Text('Your initials will show instead.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Remove', style: TextStyle(color: DJ.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await context.read<DjobsApi>().removeMyPhoto();
      if (!mounted) return;
      _apply(response);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _photoApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AccountStore>();
    final rawUrl = account.user?['photo_url'] as String?;
    final url = rawUrl?.isNotEmpty == true ? rawUrl : null;
    final name = account.name;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    final avatar = Semantics(
      button: true,
      label: url == null ? 'Add profile picture' : 'Change profile picture',
      child: Tap(
        onTap: _busy ? null : () => _pickAndUpload(hasPhoto: url != null),
        child: SizedBox(
          width: 84,
          height: 84,
          child: Stack(
            children: [
              _Photo(url: url, initials: initials, size: 80, busy: _busy),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: DJ.teal,
                    shape: BoxShape.circle,
                    border: Border.all(color: DJ.white, width: 2),
                  ),
                  child: const Icon(
                    Symbols.photo_camera_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Reveal(
      child: DjCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final stacked =
                    box.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19;
                final details =
                    widget.details ??
                    Text(
                      url == null ? 'Add profile picture' : 'Profile picture',
                      style: djDisplay(20, weight: 800),
                    );
                return stacked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [avatar, const SizedBox(height: 12), details],
                      )
                    : Row(
                        children: [
                          avatar,
                          const SizedBox(width: 14),
                          Expanded(child: details),
                        ],
                      );
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(_error!),
            ],
          ],
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({
    required this.url,
    required this.initials,
    this.size = 72,
    this.ring,
    this.busy = false,
  });

  final String? url;
  final String initials;
  final double size;
  final Color? ring;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: DJ.goldSoft,
      child: Center(
        child: Text(
          initials.isEmpty ? '?' : initials,
          textScaler: TextScaler.noScaling,
          style: dj(size * .3, weight: 800, color: DJ.goldInk),
        ),
      ),
    );
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ring ?? DJ.line, width: 2),
      ),
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            url == null
                ? fallback
                : Image.network(
                    url!,
                    fit: BoxFit.cover,
                    alignment: faceCrop,
                    errorBuilder: (_, _, _) => fallback,
                  ),
            if (busy)
              const ColoredBox(
                color: Colors.black45,
                child: Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                    semanticsLabel: 'Uploading',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ArtisanProfilePhotoCard extends StatefulWidget {
  const ArtisanProfilePhotoCard({super.key});

  @override
  State<ArtisanProfilePhotoCard> createState() =>
      _ArtisanProfilePhotoCardState();
}

class _ArtisanProfilePhotoCardState extends State<ArtisanProfilePhotoCard> {
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _sent;

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await task();
    } on ApiException catch (e) {
      error = _photoApiError(e);
    } on PlatformException catch (e) {
      error = _photoPickerError(e);
    } on FileSystemException {
      error = 'Could not read the selected photo. Take it again and retry.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (error != null) _error = error;
        });
      }
    }
  }

  Future<void> _withdraw() {
    final api = context.read<DjobsApi>();
    return _run(() async {
      await api.withdrawMyPhotoChange();
      if (!mounted) return;
      _sent = null;
      await refreshArtisan(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me!;
    final change = _sent ?? me.photoChange;
    final pending = change?['status'] == 'pending';
    final newUrl = change?['photo_url'] as String?;
    final hasPhoto = me.photoUrl?.isNotEmpty == true;

    Widget labelled(String label, String? url, Color ring, {bool locked = false}) =>
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: url?.isNotEmpty == true,
              label: url?.isNotEmpty == true ? 'See the whole picture' : null,
              child: Tap(
                onTap: url?.isNotEmpty == true
                    ? () => viewPhoto(
                        context,
                        NetworkImage(url!),
                        title: label == 'Current'
                            ? 'Profile picture'
                            : 'Waiting for approval',
                        canRemove: false,
                      )
                    : null,
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _Photo(
                        url: url,
                        initials: me.initials,
                        size: 96,
                        ring: ring,
                      ),
                      if (locked)
                        const Positioned(
                          right: -2,
                          bottom: -2,
                          child: LockStamp(),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (pending) ...[
              const SizedBox(height: 6),
              Text(label, style: dj(12.5, weight: 700)),
            ],
          ],
        );

    return Reveal(
      index: 1,
      child: DjCard(
        padding: const EdgeInsets.all(16),
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      pending ? 'New picture waiting' : 'Profile picture',
                      style: dj(16, weight: 800),
                    ),
                  ),
                  const LockedPill(),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 18,
                runSpacing: 10,
                children: [
                  labelled('Current', me.photoUrl, DJ.teal, locked: true),
                  if (pending && newUrl != null) ...[
                    Icon(Symbols.arrow_forward_rounded, color: DJ.faint),
                    labelled('Waiting', newUrl, DJ.gold),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                decoration: BoxDecoration(
                  color: DJ.sand,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Symbols.verified_user_rounded,
                      size: 20,
                      fill: 1,
                      color: DJ.teal,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        pending
                            ? 'D-JOBS is checking your earlier request. Your current picture stays until then.'
                            : hasPhoto
                            ? 'Your picture is locked to your face check, so customers know it is really you. It cannot be changed. Tap it to see it whole.'
                            : 'Your picture is locked to your face check, so customers know it is really you. It cannot be changed.',
                        style: dj(13, color: DJ.mute, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              if (pending) ...[
                const SizedBox(height: 14),
                DjButton(
                  'Withdraw request',
                  variant: BtnVariant.secondary,
                  icon: Symbols.undo_rounded,
                  loading: _busy,
                  onPressed: _busy ? null : _withdraw,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                ErrorBanner(_error!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A round lock stamp worn on a picture that cannot be changed.
class LockStamp extends StatelessWidget {
  const LockStamp({super.key, this.size = 30});
  final double size;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Locked picture',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : .4, end: 1),
        duration: still ? Duration.zero : const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        builder: (_, t, child) => Transform.scale(scale: t, child: child),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: DJ.brandNavy,
            shape: BoxShape.circle,
            border: Border.all(color: DJ.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            Symbols.lock_rounded,
            size: size * .5,
            fill: 1,
            color: DJ.gold,
          ),
        ),
      ),
    );
  }
}

/// "Locked" capsule for a card title.
class LockedPill extends StatelessWidget {
  const LockedPill({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
    decoration: BoxDecoration(
      color: DJ.goldSoft,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Symbols.lock_rounded, size: 14, fill: 1, color: DJ.goldInk),
        const SizedBox(width: 4),
        Text('Locked', style: dj(12, weight: 800, color: DJ.goldInk)),
      ],
    ),
  );
}
