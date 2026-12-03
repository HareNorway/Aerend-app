import 'dart:convert';
import 'dart:io';

/// The package hash of `lib/` (plan Q6): FNV-1a 64 over the sorted relative paths and LF-normalised contents.
String packageHash(Directory lib) {
  final List<File> files = lib.listSync(recursive: true).whereType<File>().where((File f) => f.path.endsWith('.dart')).toList()
    ..sort((File a, File b) => _rel(lib, a).compareTo(_rel(lib, b)));
  int h = 0xcbf29ce484222325;
  void add(List<int> bytes) {
    for (final int b in bytes) {
      h ^= b;
      h = h * 0x100000001b3;
    }
  }

  for (final File f in files) {
    add(utf8.encode(_rel(lib, f)));
    add(utf8.encode(f.readAsStringSync().replaceAll('\r\n', '\n')));
  }
  // Dart ints are 64-bit signed and wrap: print the two halves unsigned.
  return (h >>> 32).toRadixString(16).padLeft(8, '0') + (h & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
}

String _rel(Directory root, File f) => f.path.substring(root.path.length).replaceAll(r'\', '/');

