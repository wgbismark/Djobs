import 'dart:convert';
import 'dart:io';

import '../integration_test/tour_script.dart';

/// Writes the tour's lines as JSON, for making the voice: dart run tool/tour_dump.dart out.json
void main(List<String> args) {
  final lines = [for (final (step, say) in tour) {'step': step, 'say': say}];
  File(args.first).writeAsStringSync(jsonEncode(lines));
  stdout.writeln('${lines.length} lines');
}
