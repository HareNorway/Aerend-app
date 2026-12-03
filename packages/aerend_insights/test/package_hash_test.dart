import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/hash_lib.dart';

/// Insights plan Q6: the package lives as the same bytes in the three app repos. Each copy checks its `lib/` against
/// PACKAGE_HASH; `tool/sync.sh` writes the hash and copies the package to the other two. A copy edited by hand fails
/// here. Line endings are normalised (git on Windows may check files out with CRLF).
void main() {
  test('lib/ is the synced copy (PACKAGE_HASH)', () {
    final String want = File('PACKAGE_HASH').readAsStringSync().trim();
    expect(packageHash(Directory('lib')), want, reason: 'edit the package in one repo and run tool/sync.sh, never a copy by hand');
  });
}
