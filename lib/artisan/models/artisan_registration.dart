/// Where an artisan's registration stands, as the server words it
/// (user.artisan_registration on sign-in and GET /me, artisan.registration on GET /artisans/me).
///
/// [title] and [message] are shown exactly as they come; [nextStep] says what the app offers.
class ArtisanRegistration {
  const ArtisanRegistration({
    required this.state,
    required this.title,
    required this.message,
    required this.nextStep,
    this.againState,
    this.againAllowed,
    this.againFrom,
  });

  final String state, title, message;

  /// wait · send_more · register_again · register_again_later · contact_support · none
  final String nextStep;

  /// register_again: {state, allowed, from} from GET /artisans/me, when the server sends it.
  final String? againState;
  final bool? againAllowed;
  final DateTime? againFrom;

  static const wait = 'wait',
      sendMore = 'send_more',
      registerAgain = 'register_again',
      registerAgainLater = 'register_again_later',
      contactSupport = 'contact_support',
      none = 'none';

  /// Approved: the normal artisan home.
  bool get approved => nextStep == none;

  /// Turned down (for now or for good).
  bool get notApproved =>
      nextStep == registerAgain ||
      nextStep == registerAgainLater ||
      nextStep == contactSupport;

  /// The "Register again" button: only when the server offers it (and does not say no).
  bool get canRegisterAgain =>
      nextStep == registerAgain && againAllowed != false;

  static String _s(Object? v) =>
      v is String ? v.trim() : (v == null ? '' : '$v'.trim());

  /// null when [raw] isn't a registration (null = not an artisan).
  static ArtisanRegistration? parse(Object? raw, {Object? registerAgain}) {
    if (raw is! Map) return null;
    final again = raw['register_again'] is Map
        ? raw['register_again'] as Map
        : registerAgain is Map
        ? registerAgain
        : null;
    final state = _s(raw['state']);
    var next = _s(raw['next_step']).toLowerCase();
    if (next.isEmpty) {
      // Older answers without next_step: work it out from the state.
      next = switch (state) {
        'approved' || 'active' => none,
        'info_requested' => sendMore,
        'rejected' || 'not_approved' => contactSupport,
        _ => wait,
      };
    }
    const known = {
      wait,
      sendMore,
      ArtisanRegistration.registerAgain,
      registerAgainLater,
      contactSupport,
      none,
    };
    if (!known.contains(next))
      next = wait; // something new: just show the message
    final allowed = again?['allowed'];
    return ArtisanRegistration(
      state: state,
      title: _s(raw['title']),
      message: _s(raw['message']),
      nextStep: next,
      againState: again == null ? null : _s(again['state']),
      againAllowed: allowed is bool ? allowed : null,
      againFrom: DateTime.tryParse(_s(again?['from'])),
    );
  }
}
