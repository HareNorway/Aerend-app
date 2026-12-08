import '../../../networking/api_constant.dart';

/// v4 test (2026-12-08): the public pages the share buttons point at. They live on the backend host, like the
/// Gullbillett link `/verv/{code}`: a friend without the app gets a real page (store, post) with «Åpne i Ærend».
/// Before, the store shared `aerend.no/{slug}` (no such page), the store page copied an `aerend://` link only the
/// app can open, and feed posts shared text with «(Links coming soon)».
class DelLenker {
  DelLenker._();

  /// The backend's web root: the API domain without a trailing `/` or `/api`.
  static String get _rot {
    var d = BaseUrl.domain.trim();
    while (d.endsWith('/')) {
      d = d.substring(0, d.length - 1);
    }
    if (d.endsWith('/api')) d = d.substring(0, d.length - 4);
    return d;
  }

  /// A store: its feed slug, or its id (the server sends an id to the store's own address).
  static String butikk(String slugEllerId) => '$_rot/butikk/${Uri.encodeComponent(slugEllerId)}';

  /// A feed post.
  static String innlegg(String postId) => '$_rot/innlegg/${Uri.encodeComponent(postId)}';
}
