import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:djobs/core/api/api_client.dart';

void main() {
  test('a server page the app can’t read shows its number', () {
    final e = ApiException.from(http.Response('<html>Bad gateway</html>', 502));
    expect(e.status, 502);
    expect(e.message, 'Something went wrong. Please try again. (Error 502)');
  });

  test('the server’s own words are shown as they are', () {
    final e = ApiException.from(http.Response(jsonEncode({'detail': 'Take the photo again.', 'code': 'X'}), 422));
    expect(e.message, 'Take the photo again.');
    expect(e.code, 'X');
  });

  test('field messages may be a list or one text; neither hides the reason', () {
    final e = ApiException.from(
      http.Response(
        jsonEncode({
          'title': 'Check the form',
          'code': 12,
          'errors': {
            'selfie': 'The selfie must be an image.',
            'purpose': ['Choose one.'],
          },
        }),
        422,
      ),
    );
    expect(e.message, 'Check the form');
    expect(e.code, '12');
    expect(e.fields['selfie'], ['The selfie must be an image.']);
    expect(e.fields['purpose'], ['Choose one.']);
  });

  test('an answer without words still shows the number', () {
    expect(ApiException.from(http.Response('{}', 500)).message, 'Something went wrong. (Error 500)');
  });
}
