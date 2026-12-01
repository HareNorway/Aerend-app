/// Perf plan Step 7 (C7): a width in Cloudinary image URLs.
///
/// The feed's pictures were asked for with `f_auto,q_auto` only, so the CDN sent the upload at its full size and
/// the phone scaled it down. [cloudinaryMedBredde] adds `w_<px>,c_limit`: the CDN sends a picture no wider than
/// the widget needs (`c_limit` never enlarges and keeps the proportions). The width is rounded up to one of a
/// few steps ([cloudinaryBreddeTrinn]) so the CDN keeps few variants of each picture.
///
/// Only Cloudinary *image* delivery URLs are touched (`res.cloudinary.com/<cloud>/image/upload/…`, and the still
/// frame of a video, `…/video/upload/….jpg`). Any other URL — another host, a video stream, a raw file, a fetch
/// URL — comes back exactly as it was. A URL that already has a width or its own crop is left alone, so calling
/// this twice changes nothing.
library;

/// The widths asked for, in device pixels.
const List<int> cloudinaryBreddeTrinn = [160, 320, 480, 720, 1080, 1440, 2160];

/// [px] rounded up to the next step (the largest step for anything wider).
int cloudinaryBreddeFor(num px) {
  for (final t in cloudinaryBreddeTrinn) {
    if (px <= t) return t;
  }
  return cloudinaryBreddeTrinn.last;
}

final RegExp _versjon = RegExp(r'^v\d+$');
final RegExp _bildeEnde = RegExp(r'\.(jpe?g|png|webp|avif|gif|heic)$', caseSensitive: false);

/// Cloudinary's transformation keys (`<key>_<value>`): a path part made only of these is a transformation, not
/// a folder of the public id.
const Set<String> _nokler = {
  'a', 'ac', 'af', 'ar', 'b', 'bo', 'br', 'c', 'co', 'cs', 'd', 'dl', 'dn', 'dpr', 'du', 'e', 'eo', 'f', 'fl', 'fn', 'fps', //
  'g', 'h', 'ki', 'l', 'o', 'p', 'pg', 'q', 'r', 'so', 'sp', 't', 'u', 'vc', 'vs', 'w', 'x', 'y', 'z',
};

/// The keys that already decide the picture's size: with one of them present the URL is left as it is.
const Set<String> _storrelse = {'w', 'h', 'c', 'ar', 'dpr', 't'};

String? _nokkel(String del) {
  final i = del.indexOf('_');
  if (i <= 0) return null;
  final k = del.substring(0, i);
  return _nokler.contains(k) ? k : null;
}

bool _erTransformasjon(String segment) => segment.isNotEmpty && segment.split(',').every((d) => _nokkel(d) != null);

/// [url] with `w_<step>,c_limit` for a widget [px] device pixels wide; unchanged when it is not a Cloudinary image
/// URL, when it already carries a size, or when [px] is not a positive number.
String cloudinaryMedBredde(String url, num? px) {
  if (px == null || px.isNaN || px <= 0 || url.isEmpty) return url;
  final Uri? u = Uri.tryParse(url);
  if (u == null || !u.hasScheme || u.host.toLowerCase() != 'res.cloudinary.com') return url;
  final seg = u.pathSegments;
  // <cloud>/<image|video>/upload/[transformations…/][v<version>/]<public id>
  final up = seg.indexOf('upload');
  if (up != 2 || seg.length < up + 2) return url;
  final type = seg[1];
  if (type != 'image' && !(type == 'video' && _bildeEnde.hasMatch(u.path))) return url;

  // The transformation parts: everything between `upload` and the version when there is one, else the leading
  // parts that are made of transformation keys only (never the last part: that is the picture itself).
  final rest = seg.sublist(up + 1);
  if (rest.last.isEmpty) return url; // no picture named
  // A signed URL (`s--…--`) is only valid exactly as it was signed.
  if (rest.any((r) => r.startsWith('s--'))) return url;
  final v = rest.indexWhere(_versjon.hasMatch);
  var antall = 0;
  if (v >= 0) {
    // Something before the version that is not a known transformation: an unknown shape, leave it.
    if (!rest.sublist(0, v).every(_erTransformasjon)) return url;
    antall = v;
  } else {
    while (antall < rest.length - 1 && _erTransformasjon(rest[antall])) {
      antall++;
    }
  }
  final trans = rest.sublist(0, antall);
  for (final t in trans) {
    for (final d in t.split(',')) {
      if (_storrelse.contains(_nokkel(d))) return url;
    }
  }

  final bredde = 'w_${cloudinaryBreddeFor(px)},c_limit';
  // Text surgery on the original string: nothing else in the URL is re-encoded or reordered.
  const merke = '/upload/';
  final at = url.indexOf(merke);
  if (at < 0) return url;
  final etter = at + merke.length;
  if (trans.isEmpty) return '${url.substring(0, etter)}$bredde/${url.substring(etter)}';
  // Into the first transformation part: `f_auto,q_auto` → `f_auto,q_auto,w_720,c_limit`.
  final slutt = url.indexOf('/', etter);
  if (slutt < 0 || url.substring(etter, slutt) != trans.first) return url;
  return '${url.substring(0, slutt)},$bredde${url.substring(slutt)}';
}
