import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/update/update.dart';

void main() {
  const url = 'https://x.test/apps/shelf/latest.json';
  final sha = 'a' * 64;
  String note(int build, {Map<String, dynamic>? android}) =>
      '{"version":"1.0.$build","build":$build,"files":{"android":${android == null ? '{"file":"karots-shelf-1.0.$build-android.apk","sha256":"$sha","size":1}' : '"x"'}}}';

  test('APP-2 a newer build is offered, its file next to the note', () {
    final o = offerFrom(note(7), noteUrl: url, own: 6, platform: 'android')!;
    expect(o.version, '1.0.7');
    expect(o.url, 'https://x.test/apps/shelf/karots-shelf-1.0.7-android.apk');
    expect(o.sha256, sha);
  });

  test('APP-2 the same or an older build, another platform or a bad note → nothing', () {
    expect(offerFrom(note(6), noteUrl: url, own: 6, platform: 'android'), isNull);
    expect(offerFrom(note(5), noteUrl: url, own: 6, platform: 'android'), isNull);
    expect(offerFrom(note(7), noteUrl: url, own: 6, platform: 'windows'), isNull);
    expect(
      offerFrom(
        note(7, android: {}),
        noteUrl: url,
        own: 6,
        platform: 'android',
      ),
      isNull,
    );
    expect(offerFrom('<html>', noteUrl: url, own: 6, platform: 'android'), isNull);
    expect(offerFrom(note(7).replaceAll(sha, 'abc'), noteUrl: url, own: 6, platform: 'android'), isNull);
    expect(offerFrom(note(7).replaceAll('karots-shelf', '../evil'), noteUrl: url, own: 6, platform: 'android'), isNull);
  });
}
