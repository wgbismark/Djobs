import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/artisan/state/session_store.dart';

void main() {
  test('server profile restores and clears a pending detail change', () {
    final request = <String, dynamic>{
      'id': 'change-1',
      'status': 'pending',
      'proposed': {'full_name': 'Kofi Mensah'},
    };
    final profile = <String, dynamic>{
      'id': 'artisan-1',
      'full_name': 'Ama Mensah',
      'status': 'under_review',
      'categories': ['plumbing'],
      'skills': [],
      'pending_detail_change': request,
    };
    final session = SessionStore()
      ..adopt({'id': 'user-1'}, 'Ama Mensah', profile);

    expect(session.me!.pendingChange, request);

    session.updateFromServerProfile({
      ...profile,
      'pending_detail_change': null,
    });

    expect(session.me!.pendingChange, isNull);
    session.dispose();
  });
}
