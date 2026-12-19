import 'package:url_launcher/url_launcher.dart';

/// D-JOBS support. The only number to use anywhere in the app.
const supportNumber = '020 181 3106';
const supportDial = '+233201813106';

Future<void> callSupport() => launchUrl(Uri.parse('tel:$supportDial'));
