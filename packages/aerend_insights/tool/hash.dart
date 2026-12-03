import 'dart:io';

import 'hash_lib.dart';

/// Prints the package hash of `lib/` (tool/sync.sh writes it to PACKAGE_HASH).
void main() => stdout.writeln(packageHash(Directory('lib')));
