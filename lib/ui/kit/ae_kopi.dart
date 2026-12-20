import 'package:flutter/services.dart';

import 'ae_haptic.dart';
import 'kfolelse.dart';

/// V3-P7: copying to the clipboard is a small success: the text is copied exactly as `Clipboard.setData` did
/// (an error still reaches the caller), then the firm «it worked» tap ([AeHaptikk.fast], a new vibration, so
/// `kglattVib: false` keeps the old silence) plays while `KFolelse.suksess` is on. The caller's toast stays.
Future<void> aeKopier(String tekst) async {
  await Clipboard.setData(ClipboardData(text: tekst));
  if (KFolelse.suksess) AeHaptikk.fast(ny: true);
}
