/// Every image the app looks for. Drop a file at the path and it appears;
/// until then each spot shows a branded fallback. See ASSETS.md.
class Img {
  Img._();

  // Photos
  static const welcomeHero = 'assets/images/hero/welcome.jpg';
  static const authHero = 'assets/images/hero/auth.jpg';
  static String category(String id) => 'assets/images/categories/$id.jpg';
  static String person(String id) => 'assets/images/people/$id.jpg';

  // Illustrations (SVG from unDraw, recoloured to D-JOBS gold #E3A72F)
  static const illoEmptyBookings = 'assets/images/illustrations/empty_bookings.svg';
  static const illoConfirmed = 'assets/images/illustrations/booking_confirmed.svg';
  static const illoThanks = 'assets/images/illustrations/thanks.svg';
  static const illoAddress = 'assets/images/illustrations/address.svg';
  static const illoWaiting = 'assets/images/illustrations/waiting.svg';
  static const illoCancelled = 'assets/images/illustrations/cancelled.svg';
  static const illoNotSure = 'assets/images/illustrations/not_sure.svg';
}
