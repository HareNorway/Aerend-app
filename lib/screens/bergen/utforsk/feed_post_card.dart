import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:video_player/video_player.dart';

import '../../../data/feed/feed_offer.dart';
import '../../../data/feed/feed_tab_item.dart';
import '../../../data/ops/butikk_models.dart';
import '../../../networking/feed/feed_cloudinary_config.dart';
import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_motion.dart';
import '../../common/auth/launch/lf_widgets.dart';
import '../kit/bergen_css.dart' show rgba;
import 'feed_icons.dart';
import 'feed_tilbud.dart';
import '../../../services/customer/client_flags.dart';
import 'utforsk_copy.dart';
import '../kit/bergen_motion.dart' show BergenOnce;
import '../kit/bergen_perf.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../kit/bergen_bilde.dart';
import '../kit/delivery_line.dart';

/// One feed post, as the Launch prototype draws it (`{{ poster }}` L5498–5560
/// in `Ærend Kunde Launch.dc.html`, design px): a glass card with the media on
/// top — the shop's logo, name, meta and «Følg» over a scrim, and for a video
/// the play button, the duration pill, the mute disc and the progress line —
/// and under it the like pill, share and the post's kind in mint, the title
/// with its chevron, the text, the «Du bestilte …» hint, a rule, and the price
/// with the shop's open state beside the CTA.
///
/// Presentation only: every tap is a callback, so the tab decides what a like
/// or a follow means and the card never talks to the network.
///
/// The flag beside share reports the post (backend plan Step 9; the design
/// has no report button, and app stores expect one for user content).
///
/// Partner Feed Step 9 (spec §7, PFD6): a post from an offer
/// ([FeedTabItem.isOffer]) mirrors the Partner preview «Innlegg ·
/// forhåndsvisning av tilbud» inside this frame — up to four pictures to swipe
/// (4:3) with the gold «Tilbud» pill, the «1/4» counter and the dots; the
/// price block (`fra` · price · struck before-price · `−21 %`), the end line
/// and a product row with its CTA. An offer that is over shows «Tilbudet er
/// over» and the ordinary price. Product posts are unchanged.
class FeedPostCard extends StatefulWidget {
  const FeedPostCard({
    super.key,
    required this.item,
    this.store,
    this.orderedDaysAgo,
    this.liked,
    this.likeCount,
    this.following,
    this.playing = false,
    this.onOpen,
    this.onProfil,
    this.onLike,
    this.onComments,
    this.onShare,
    this.onReport,
    this.onFollow,
    this.onCta,
    this.onPlay,
    this.onStop,
    this.showLikeCount = true,
    this.showShare = true,
    this.detalj = false,
  });

  final FeedTabItem item;

  /// On the post's own page (parity Step 8): no chevron on the title, and no
  /// price / CTA row for a post without a shop — there is nothing further to
  /// open.
  final bool detalj;

  /// The shop behind the post, once the store read has answered: open state,
  /// delivery minutes and distance. Null renders the card without them.
  final BergenStoreInfo? store;

  /// Days since the customer last ordered from this shop; null when never.
  final int? orderedDaysAgo;

  /// Optimistic overrides; null falls back to the item.
  final bool? liked;
  final int? likeCount;
  final bool? following;

  /// True while this card's video is the one playing.
  final bool playing;

  final VoidCallback? onOpen;

  /// The store's logo and name open its profile (new Bergen `p.profil`,
  /// L5592–5610); null for a post with no store behind it.
  final VoidCallback? onProfil;
  final VoidCallback? onLike;
  final VoidCallback? onComments;

  /// The share key, with its own context as the share sheet's anchor (iOS 26: `delTrygt`).
  final ValueChanged<BuildContext>? onShare;

  /// «Rapporter»: the flag beside share; hidden when null.
  final VoidCallback? onReport;
  final VoidCallback? onFollow;
  final VoidCallback? onCta;
  final VoidCallback? onPlay;
  final VoidCallback? onStop;

  /// The admin panel's feed switches (Step 13): «Antall likes» off keeps the
  /// heart but drops the number; «Deling» off drops the share button.
  final bool showLikeCount;
  final bool showShare;

  /// Test kill-switch: widget tests have no image host, so the media area
  /// keeps its tint and skips the network image.
  static bool loadImages = true;

  /// Design tint behind the media while it loads, by category.
  static LinearGradient tintFor(String? category, {required bool video}) {
    if (video) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF22414C), Color(0xFF1B333C)],
      );
    }
    final (a, b) = switch (category) {
      'restaurant' => (const Color(0xFFF6D9B4), const Color(0xFFD2854A)),
      'bakeri' => (const Color(0xFFFBEFDA), const Color(0xFFEBD3A6)),
      'gront' => (const Color(0xFFEAF3E6), const Color(0xFFCFE3D0)),
      'mote' => (const Color(0xFFEFE6F2), const Color(0xFFB79BC4)),
      _ => (const Color(0xFFEAF3F5), const Color(0xFFC9DFE5)),
    };
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [a, b],
    );
  }

  /// `p.h` — the media height on the 390 frame, from the media's own ratio.
  static double mediaHeightFor(FeedTabItem item) {
    final m = item.media;
    if (m.width <= 0 || m.height <= 0) return 230;
    final h = 358 * m.height / m.width;
    // The design's cards run 220–250px (`p.h`).
    return h.clamp(220.0, 250.0);
  }

  /// `400 m` / `1,4 km`.
  static String? distanceLabel(double? km) {
    if (km == null || km <= 0) return null;
    if (km < 1) return UtforskCopy.a1_feed_distance_m((km * 1000).round());
    final text = km < 10
        ? km.toStringAsFixed(1).replaceAll('.', ',')
        : km.round().toString();
    return UtforskCopy.a1_feed_distance_km(text);
  }

  /// `i dag 09:10` / `for 1 t` / `i går` / `for 3 d`.
  static String whenLabel(DateTime? at, {DateTime? now}) {
    if (at == null) return '';
    final local = at.toLocal();
    final ref = now ?? DateTime.now();
    final diff = ref.difference(local);
    if (diff.inMinutes < 60) {
      return UtforskCopy.a1_feed_time_minutes(diff.inMinutes.clamp(1, 59));
    }
    if (diff.inHours < 6) return UtforskCopy.a1_feed_time_hours(diff.inHours);
    final sameDay =
        local.year == ref.year &&
        local.month == ref.month &&
        local.day == ref.day;
    if (sameDay) {
      final hh = local.hour.toString().padLeft(2, '0');
      final mm = local.minute.toString().padLeft(2, '0');
      return UtforskCopy.a1_feed_time_today('$hh:$mm');
    }
    final yesterday = ref.subtract(const Duration(days: 1));
    if (local.year == yesterday.year &&
        local.month == yesterday.month &&
        local.day == yesterday.day) {
      return UtforskCopy.a1_feed_time_yesterday;
    }
    return UtforskCopy.a1_feed_time_days(diff.inDays.clamp(2, 999));
  }

  /// `Du bestilte herfra for to uker siden`.
  static String? hintFor(int? daysAgo) {
    if (daysAgo == null || daysAgo < 0) return null;
    if (daysAgo < 14) return UtforskCopy.a1_feed_hint_ordered_days(daysAgo);
    return UtforskCopy.a1_feed_hint_ordered_weeks(daysAgo ~/ 7);
  }

  @override
  State<FeedPostCard> createState() => _FeedPostCardState();
}

class _FeedPostCardState extends State<FeedPostCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  // `hjertePop .42s cubic-bezier(.3,1.4,.5,1)`: 1 → 1.45 at 45 % → 1, the
  // timing function applied per keyframe segment, as CSS does.
  late final Animation<double> _popScale = _pop.drive(
    TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1, end: 1.45).chain(CurveTween(curve: _spring)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.45, end: 1).chain(CurveTween(curve: _spring)),
        weight: 55,
      ),
    ]),
  );
  static const Cubic _spring = Cubic(.3, 1.4, .5, 1);

  /// `#ae-mark`.
  static const String _aeMark = 'assets/svgs/dashboard/ae_mark.svg';

  VideoPlayerController? _video;
  double _progress = 0;

  /// The offer variant's picture strip and the page it shows.
  PageController? _sider;
  int _side = 0;

  bool get _liked => widget.liked ?? widget.item.isLiked;
  bool get _following =>
      widget.following ?? widget.item.store?.isFollowing ?? false;
  int get _likes => widget.likeCount ?? widget.item.likeCount;

  @override
  void initState() {
    super.initState();
    BergenPerf.foreground.addListener(_onForeground);
    if (widget.playing) WidgetsBinding.instance.addPostFrameCallback((_) => _startVideo());
  }

  /// A playing video pauses while the app is in the background (parity plan §3).
  void _onForeground() {
    final c = _video;
    if (c == null || !c.value.isInitialized) return;
    if (BergenPerf.foreground.value) {
      if (widget.playing) c.play();
    } else {
      c.pause();
    }
  }

  @override
  void didUpdateWidget(FeedPostCard old) {
    super.didUpdateWidget(old);
    if (widget.playing && !old.playing) _startVideo();
    if (!widget.playing && old.playing) _stopVideo();
    if (widget.liked == true && old.liked != true) _bump();
    // A reload with fewer pictures must not leave the counter at «4/2».
    final n = widget.item.mediaItems.length;
    if (_side > 0 && _side >= n) _side = n == 0 ? 0 : n - 1;
  }

  void _bump() {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) return;
    _pop.forward(from: 0);
  }

  Future<void> _startVideo() async {
    final url = widget.item.media.cloudinaryUrl(FeedCloudinaryConfig.cloudName);
    final c = VideoPlayerController.networkUrl(Uri.parse(url));
    _video = c;
    try {
      await c.initialize();
      if (!mounted || _video != c) {
        await c.dispose();
        return;
      }
      await c.setLooping(true);
      await c.setVolume(0); // the design plays muted («stumt»)
      c.addListener(_onTick);
      await c.play();
      setState(() {});
    } catch (_) {
      // A video that will not load falls back to its poster; the tab is told
      // so the play button returns.
      if (mounted) widget.onStop?.call();
    }
  }

  void _onTick() {
    final c = _video;
    if (c == null || !c.value.isInitialized) return;
    final total = c.value.duration.inMilliseconds;
    if (total <= 0) return;
    final p = c.value.position.inMilliseconds / total;
    if ((p - _progress).abs() > .01 && mounted) setState(() => _progress = p);
  }

  Future<void> _stopVideo() async {
    final c = _video;
    _video = null;
    _progress = 0;
    if (c != null) {
      c.removeListener(_onTick);
      await c.dispose();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    BergenPerf.foreground.removeListener(_onForeground);
    _pop.dispose();
    _sider?.dispose();
    final c = _video;
    _video = null;
    if (c != null) {
      c.removeListener(_onTick);
      c.dispose();
    }
    super.dispose();
  }

  static const _glassBg = [
    CssLinear(180, [Color.fromRGBO(255, 255, 255, .14), Color.fromRGBO(255, 255, 255, .05)]),
  ];

  // Bergen 29 Oct (L5669–5723): the card is a 28px glass block with a 5px
  // bottom edge, the media an inset 21px tile with its own edge and inner
  // ring, and the card rises 12px as it appears (`spOpp .5s`).
  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final h = FeedPostCard.mediaHeightFor(item);

    return Padding(
      key: Key('a1_feed_post_${item.id}'),
      padding: const EdgeInsets.only(top: 16),
      child: BergenOnce(
        durationMs: 500,
        builder: (context, p, child) {
          final e = cssEaseOut.transform(p);
          return Opacity(opacity: e, child: Transform.translate(offset: Offset(0, 12 * (1 - e)), child: child));
        },
        // `.mk5h` (utfFeed): white, a `--lys-kant-farge` ring and the card shadow in Lys.
        child: CssBox(
          radius: BorderRadius.circular(28),
          bg: context.aeM(_glassBg, const [CssSolid(LysPalett.hvit)]),
          shadows: context.aeM([
            CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .28)),
            CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .1)),
            CssShadow(0, 5, 0, 0, rgba(8, 28, 36, .45)),
            CssShadow(0, 26, 30, -18, rgba(3, 14, 20, .85)),
          ], const [CssShadow(0, 0, 0, 1, LysPalett.kantFarge), ...LysPalett.kortskygge]),
          padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CssBox(
                radius: BorderRadius.circular(21),
                shadows: [
                  CssShadow(0, 3, 0, 0, rgba(4, 18, 26, .5)),
                  CssShadow(0, 12, 18, -12, rgba(3, 14, 20, .9)),
                ],
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(21),
                  child: _tile(
                    tilbud: item.isOffer,
                    h: h,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (item.isOffer) _tilbudMedia(context) else _media(context, h),
                        // The tile's inner ring.
                        IgnorePointer(
                          child: CssBox(
                            radius: BorderRadius.circular(21),
                            shadows: [
                              CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .34)),
                              CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .14)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (item.isOffer && item.mediaItems.length > 1) _prikker(context),
              if (item.isOffer) _tilbudBody(context) else _body(context),
            ],
          ),
        ),
      ),
    );
  }

  // ── Media ───────────────────────────────────────────────────────────────

  Widget _media(BuildContext context, double h) {
    final item = widget.item;
    final video = item.media.isVideo;
    final poster = item.media.posterUrl(FeedCloudinaryConfig.cloudName);
    final playing =
        widget.playing && _video != null && _video!.value.isInitialized;

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: FeedPostCard.tintFor(item.category, video: video),
          ),
        ),
        // The tint's light and depth, under the photo.
        CssBox(
          bg: [
            CssRadial(
              [rgba(255, 255, 255, .22), rgba(255, 255, 255, 0)],
              stops: const [0, .6],
              rx: .9,
              ry: .8,
              cx: .28,
              cy: .22,
            ),
            CssLinear(180, [rgba(18, 40, 50, .38), rgba(10, 26, 34, .72)]),
          ],
        ),
        // «Bilde fra …» while the photo is on its way (or missing).
        Align(
          alignment: Alignment(0, (video ? .76 : .54) * 2 - 1),
          child: _placeholderChip(item.publisherName),
        ),
        if (poster.isNotEmpty && FeedPostCard.loadImages)
          // Perf Step 7 (C7): a Cloudinary picture is asked for at the width it is decoded at.
          CachedNetworkImage(memCacheWidth: BergenPerf.decodeWidth, 
            imageUrl: BergenBilde.url(poster, BergenPerf.decodeWidth),
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 300),
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
          ),
        if (playing)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: _video!.value.size.width,
              height: _video!.value.size.height,
              child: VideoPlayer(_video!),
            ),
          ),
        // The scrim; a tap on it opens the shop (or stops a playing video).
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: playing ? widget.onStop : widget.onOpen,
          child: CssBox(
            bg: [
              CssLinear(
                180,
                [
                  rgba(10, 24, 32, .5),
                  rgba(10, 24, 32, .12),
                  rgba(10, 24, 32, 0),
                  rgba(10, 24, 32, 0),
                  rgba(10, 24, 32, .28),
                ],
                const [0, .24, .44, .72, 1],
              ),
            ],
          ),
        ),
        Positioned(top: 10, left: 10, right: 10, child: _header(context)),
        if (video) ...[
          if (!widget.playing)
            Center(
              child: LfPress(
                key: Key('a1_feed_play_${item.id}'),
                onTap: widget.onPlay,
                scale: .92,
                ms: 180,
                child: Semantics(
                  button: true,
                  label: UtforskCopy.a1_feed_video_play,
                  child: CssBox(
                    width: 52,
                    height: 52,
                    radius: BorderRadius.circular(26),
                    bg: [CssSolid(rgba(10, 26, 34, .38))],
                    border: Border.all(color: rgba(255, 255, 255, .7), width: 1.5),
                    shadows: [CssShadow(0, 10, 22, -10, rgba(0, 10, 16, .7))],
                    child: Padding(
                      padding: const EdgeInsets.only(left: 3),
                      child: Center(child: feedIcon(FeedIcons.playBig, 19)),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 12,
            bottom: 12,
            child: GestureDetector(
              onTap: widget.playing ? widget.onStop : widget.onPlay,
              child: _durationPill(playing: widget.playing),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Semantics(
              label: widget.playing
                  ? UtforskCopy.a1_feed_video_muted_stop
                  : UtforskCopy.a1_feed_video_muted,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: rgba(10, 26, 34, .55),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: feedIcon(FeedIcons.mute, 15),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2.5,
            child: ColoredBox(color: rgba(255, 255, 255, .16)),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2.5,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: playing ? _progress.clamp(0.0, 1.0) : 0,
                heightFactor: 1,
                child: const ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _placeholderChip(String name) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
    decoration: BoxDecoration(
      color: rgba(10, 26, 34, .32),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: rgba(255, 255, 255, .22)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        feedIcon(FeedIcons.camera, 14),
        const SizedBox(width: 7),
        Text(
          UtforskCopy.a1_feed_image_from(name),
          style: inter(11.5, weight: FontWeight.w700, color: rgba(255, 255, 255, .88)),
        ),
      ],
    ),
  );

  Widget _durationPill({required bool playing}) => Container(
    padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
    decoration: BoxDecoration(
      color: rgba(10, 26, 34, .55),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (playing)
          // `glod 1.2s ease-in-out infinite`.
          LfLoop(
            frozenMs: 600,
            builder: (context, t, child) => Opacity(
              opacity: kf((t % 1200) / 1200, const [0, .5, 1], const [.7, 1, .7], cssEaseInOut),
              child: child,
            ),
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: Color(0xFFF26D3D), shape: BoxShape.circle),
            ),
          )
        else
          feedIcon(FeedIcons.playBig, 9),
        const SizedBox(width: 6),
        Text(
          widget.item.media.durationLabel,
          style: inter(11, weight: FontWeight.w800).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );

  Widget _header(BuildContext context) {
    final item = widget.item;
    final store = widget.store;
    final shadow = [Shadow(color: rgba(0, 10, 16, .6), blurRadius: 6, offset: const Offset(0, 1))];
    final metaParts = <String>[
      if ((item.bydel ?? item.locationName ?? '').isNotEmpty)
        (item.bydel ?? item.locationName)!,
      if (FeedPostCard.distanceLabel(store?.distanceKm) case final d?) d,
      if (item.publishedAt != null) FeedPostCard.whenLabel(item.publishedAt),
    ];
    var meta = metaParts.join(' · ');
    if (item.isFromAerend) meta += ' · ${UtforskCopy.a1_feed_published_by_aerend}';
    // Customer Step 11 (Addendum §10 #4, `cus.feed.disclosure`): an agent-written post says so.
    final disclosure = item.disclosure && ClientFlags.on(ClientFlags.feedDisclosure);

    final profil = item.store != null ? widget.onProfil : null;
    return Row(
      children: [
        GestureDetector(key: const Key('a1_feed_profil_logo'), behavior: HitTestBehavior.opaque, onTap: profil, child: _logo(context)),
        const SizedBox(width: 9),
        Expanded(
          child: GestureDetector(
            key: const Key('a1_feed_profil_navn'),
            behavior: HitTestBehavior.opaque,
            onTap: profil,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      item.publisherName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: jakarta(14.5, em: -0.01, shadows: shadow),
                    ),
                  ),
                  if (item.store != null) ...[
                    const SizedBox(width: 5),
                    // The «bergensk» dot: a Bergen shop behind the post.
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2C14E),
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: rgba(242, 193, 78, .9), blurRadius: 6)],
                      ),
                    ),
                  ],
                ],
              ),
              if (disclosure)
                Text(
                  UtforskCopy.cus_feed_disclosure,
                  key: const Key('cus-feed-disclosure'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inter(10.5, weight: FontWeight.w700, color: const Color(0xFFF2C14E)).copyWith(shadows: shadow),
                ),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(10.5, weight: FontWeight.w700, color: rgba(255, 255, 255, .85)).copyWith(
                  shadows: [Shadow(color: rgba(0, 10, 16, .6), blurRadius: 5, offset: const Offset(0, 1))],
                ),
              ),
            ],
          ),
          ),
        ),
        if (item.store != null) ...[
          const SizedBox(width: 9),
          _followPill(context),
        ],
      ],
    );
  }

  Widget _logo(BuildContext context) {
    final item = widget.item;
    final url = item.store?.logoUrl ?? item.publisherLogoUrl;
    final name = item.publisherName.trim();
    final initials = name.isEmpty
        ? 'Æ'
        : name
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w.characters.first.toUpperCase())
              .join();

    Widget tile;
    if (url != null && url.isNotEmpty && FeedPostCard.loadImages) {
      tile = CachedNetworkImage(memCacheWidth: BergenPerf.decodeWidth, 
        imageUrl: BergenBilde.url(url, BergenPerf.decodeWidth),
        fit: BoxFit.cover,
        // The tile while the logo loads too, so the slot is never empty.
        placeholder: (_, __) => _initialsTile(initials),
        errorWidget: (_, __, ___) => _initialsTile(initials),
      );
    } else if (item.store == null) {
      tile = Container(
        color: const Color(0xFF1E4F5C),
        alignment: Alignment.center,
        child: SvgPicture.asset(_aeMark, width: 22, height: 14, colorFilter: const ColorFilter.mode(Color(0xFFF5F3EF), BlendMode.srcIn)),
      );
    } else {
      tile = _initialsTile(initials);
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 38,
          height: 38,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            // 29 Oct: a white ring, a 3px edge and the drop.
            boxShadow: [
              BoxShadow(color: rgba(255, 255, 255, .85), spreadRadius: 1.5),
              BoxShadow(color: rgba(4, 18, 26, .5), offset: const Offset(0, 3)),
              BoxShadow(color: rgba(0, 10, 16, .8), offset: const Offset(0, 10), blurRadius: 14 / 2, spreadRadius: -8),
            ],
          ),
          child: tile,
        ),
        // `p.avAerend`: published by Ærend on the shop's behalf.
        if (item.isFromAerend && item.store != null)
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: const Color(0xFF1E4F5C),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              alignment: Alignment.center,
              child: SvgPicture.asset(_aeMark, width: 10, height: 6, colorFilter: const ColorFilter.mode(Color(0xFFF5F3EF), BlendMode.srcIn)),
            ),
          ),
      ],
    );
  }

  Widget _initialsTile(String initials) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2A6272), Color(0xFF1E4F5C)],
      ),
    ),
    alignment: Alignment.center,
    child: Text(initials, style: jakarta(13)),
  );

  Widget _followPill(BuildContext context) {
    final on = _following;
    return Semantics(
      button: true,
      selected: on,
      label: on ? UtforskCopy.a1_feed_following : UtforskCopy.a1_feed_follow,
      child: LfPress(
        onTap: widget.onFollow,
        scale: .96,
        dy: 2,
        child: AnimatedContainer(
          key: Key('a1_feed_follow_${widget.item.id}'),
          duration: const Duration(milliseconds: 200),
          curve: cssEase,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: CssDecoration(
            gradient: on ? _orange : null,
            color: on ? null : rgba(255, 255, 255, .2),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? rgba(255, 255, 255, .35) : rgba(255, 255, 255, .55)),
            // 29 Oct: a 2.5px edge and a drop under the pill.
            boxShadow: [
              BoxShadow(color: rgba(4, 18, 26, .45), offset: const Offset(0, 2.5)),
              BoxShadow(color: rgba(0, 10, 16, .8), offset: const Offset(0, 8), blurRadius: 12 / 2, spreadRadius: -8),
            ],
          ),
          child: Text(
            on ? UtforskCopy.a1_feed_following : UtforskCopy.a1_feed_follow,
            style: inter(11, weight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  // ── Body ────────────────────────────────────────────────────────────────

  Widget _body(BuildContext context) {
    final item = widget.item;
    final store = widget.store;
    final hint = FeedPostCard.hintFor(widget.orderedDaysAgo);
    final open = store?.open ?? true;
    final price = item.priceOre;

    final String status;
    if (store == null) {
      status = '';
    } else if (!open) {
      status = store.openTime != null
          ? UtforskCopy.a1_feed_status_opens(store.openTime!)
          : UtforskCopy.a1_feed_status_closed;
    } else if (store.deliveryMinutes != null) {
      final a = store.deliveryMinutes!;
      status = UtforskCopy.a1_feed_status_open(UtforskCopy.a1_feed_eta(a, a + 10));
    } else {
      status = UtforskCopy.a1_feed_status_open_plain;
    }

    final toCart = item.hasProduct && open;
    final String ctaLabel;
    if (toCart) {
      ctaLabel = widget.orderedDaysAgo != null
          ? UtforskCopy.a1_feed_cta_add_again
          : UtforskCopy.a1_feed_cta_add;
    } else if (item.store != null) {
      ctaLabel = UtforskCopy.a1_feed_cta_store;
    } else {
      ctaLabel = UtforskCopy.a1_feed_cta_post;
    }
    final merke = UtforskCopy.a1_feed_badge(item.postType, today: item.isFromToday);
    final lys = context.lys;
    final body = item.headline != null && item.caption.trim().isNotEmpty ? item.caption : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 12, 9, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _handlinger(context, merke: merke),
          const SizedBox(height: 6),
          _tittelRad(context),
          if (body != null) ...[
            const SizedBox(height: 3),
            Text(
              body,
              // `.mk21`: `--lys-sekundar` in Lys.
              style: inter(13.5, weight: FontWeight.w500, height: 1.45, color: lys ? LysPalett.sekundar : const Color(0xFFDCE9EC)),
            ),
          ],
          if (hint != null) ...[
            const SizedBox(height: 8),
            Row(
              key: Key('a1_feed_hint_${item.id}'),
              children: [
                // `.mk5m` / `.mk1i` (p.hint): `--lys-mint-tekst`, the clock `#0B6B57` in Lys.
                feedIcon(FeedIcons.clockLaunch, 13, color: lys ? const Color(0xFF0B6B57) : null),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    hint,
                    style: inter(12, weight: FontWeight.w700, color: lys ? LysPalett.mintTekst : const Color(0xFF9FE8CF)),
                  ),
                ),
              ],
            ),
          ],
          if (!widget.detalj || item.store != null) ...[
          // 29 Oct: the price and the CTA sit in a sunken dark panel (20px,
          // 13 below the text) instead of under a rule.
          const SizedBox(height: 13),
          // `.mk5n`: `--lys-dis`, no shadow in Lys.
          CssBox(
            radius: BorderRadius.circular(20),
            bg: lys ? const [CssSolid(LysPalett.dis)] : [CssLinear(180, [rgba(4, 18, 26, .24), rgba(4, 18, 26, .1)])],
            shadows: lys
                ? const []
                : [
                    CssShadow.inset(0, 2, 5, 0, rgba(0, 0, 0, .2)),
                    CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .06)),
                    CssShadow(0, 1, 0, 0, rgba(255, 255, 255, .1)),
                  ],
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (price != null)
                      Text(
                        UtforskCopy.a1_feed_price(price ~/ 100),
                        style: jakarta(19, height: 1, color: lys ? LysPalett.tittel : Colors.white).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    if (status.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              // feedVals `statusFarge` (L20102).
                              color: open ? const Color(0xFF5CE0B8) : (lys ? const Color.fromRGBO(30, 79, 92, .3) : rgba(255, 255, 255, .4)),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            // Dispatch v3 Step 8 (guide §8): an open store whose zone is closed reads «Åpen · Bare henting nå».
                            child: DeliveryLineBuilder(
                              storeId: store?.id ?? 0,
                              builder: (context, bare) => Text(
                                bare && open && store != null ? UtforskCopy.a1_feed_status_open(DeliveryLine.deler(bareHenting: true).join(' · ')) : status,
                                key: ValueKey('feedStatus${store?.id}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                // `.mk5o`: `--lys-sekundar` in Lys.
                                style: inter(11, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color(0xFF9FD3DE)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _cta(label: ctaLabel, primary: toCart),
            ],
            ),
          ),
          ],
        ],
      ),
    );
  }

  // ── Offer posts (Partner Feed Step 9) ──────────────────────────────────

  /// The media tile's box: the product post's height from its media, the
  /// offer post's pictures at 4:3 (the Partner preview's `aspect-ratio:4/3`).
  Widget _tile({required bool tilbud, required double h, required Widget child}) =>
      // Gamification plan Step 9 (design «Feed-media»): an offer post's picture is the design's fixed 240 px (was 4:3).
      tilbud ? SizedBox(height: 240, child: child) : SizedBox(height: h, child: child);

  /// The gold «Tilbud» tag of the preview (`#F8D777 → #F2C14E`, a 2px edge).
  static const String _svgMerke =
      '<svg viewBox="0 0 24 24" fill="none" stroke="#3A2A08" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 12.5V4h8.5l8.5 8.5-8 8z M8 8.5v.01"/></svg>';

  Widget _tilbudMedia(BuildContext context) {
    final item = widget.item;
    final bilder = item.mediaItems;
    final n = bilder.length;
    final sider = _sider ??= PageController();
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          label: UtforskCopy.a1_feed_tilbud_bilder,
          value: n > 1 ? UtforskCopy.a1_feed_tilbud_bilde_av(_side + 1, n) : null,
          child: PageView.builder(
            key: Key('a1_feed_tilbud_sider_${item.id}'),
            controller: sider,
            itemCount: n == 0 ? 1 : n,
            onPageChanged: (i) => setState(() => _side = i),
            // A tap on a picture opens what the post is about.
            itemBuilder: (context, i) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpen,
              child: _tilbudBilde(n == 0 ? null : bilder[i]),
            ),
          ),
        ),
        // The scrim under the header; the swipe goes through it.
        IgnorePointer(
          child: CssBox(
            bg: [
              CssLinear(
                180,
                [rgba(10, 24, 32, .5), rgba(10, 24, 32, .12), rgba(10, 24, 32, 0), rgba(10, 24, 32, 0)],
                const [0, .24, .44, 1],
              ),
            ],
          ),
        ),
        Positioned(top: 10, left: 10, right: 10, child: _header(context)),
        // The preview's pill and counter sit top-left / top-right of the
        // picture; here under the card's header row, which owns the top edge.
        Positioned(left: 10, top: 58, child: IgnorePointer(child: _tilbudMerke())),
        if (n > 1)
          Positioned(
            right: 10,
            top: 59,
            child: IgnorePointer(
              child: Container(
                key: Key('a1_feed_tilbud_teller_${item.id}'),
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: rgba(15, 31, 43, .74), borderRadius: BorderRadius.circular(999)),
                child: Text(
                  '${_side + 1}/$n',
                  style: inter(11.5, weight: FontWeight.w800).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _tilbudBilde(FeedMediaItem? m) {
    final item = widget.item;
    final url = m == null || m.isVideo ? null : m.url;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: FeedPostCard.tintFor(item.category, video: false))),
        CssBox(
          bg: [
            CssRadial([rgba(255, 255, 255, .22), rgba(255, 255, 255, 0)], stops: const [0, .6], rx: .9, ry: .8, cx: .28, cy: .22),
            CssLinear(180, [rgba(18, 40, 50, .38), rgba(10, 26, 34, .72)]),
          ],
        ),
        Align(alignment: const Alignment(0, .4), child: _placeholderChip(item.publisherName)),
        if (url != null && FeedPostCard.loadImages)
          CachedNetworkImage(
            memCacheWidth: BergenPerf.decodeWidth,
            imageUrl: BergenBilde.url(url, BergenPerf.decodeWidth),
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 300),
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
          ),
      ],
    );
  }

  Widget _tilbudMerke() => CssBox(
    key: Key('a1_feed_tilbud_merke_${widget.item.id}'),
    height: 26,
    radius: BorderRadius.circular(999),
    padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
    bg: const [CssLinear(180, [Color(0xFFF8D777), Color(0xFFF2C14E)])],
    shadows: [
      CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .6)),
      const CssShadow(0, 2, 0, 0, Color(0xFFB8821A)),
      CssShadow(0, 8, 12, -8, rgba(3, 16, 24, .8)), // design (Gamification Step 9)
    ],
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.string(_svgMerke, width: 12, height: 12),
        const SizedBox(width: 5),
        Text(UtforskCopy.a1_feed_tilbud_merke, style: inter(12, weight: FontWeight.w800, color: const Color(0xFF3A2A08))),
      ],
    ),
  );

  /// The dots under the pictures: the shown one 16 px, the others 6 px.
  Widget _prikker(BuildContext context) {
    final n = widget.item.mediaItems.length;
    final lys = context.lys;
    return Padding(
      key: Key('a1_feed_tilbud_prikker_${widget.item.id}'),
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < n; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            AnimatedContainer(
              key: Key('a1_feed_tilbud_prikk_$i'),
              duration: const Duration(milliseconds: 200),
              curve: cssEase,
              width: i == _side ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                // Design «Feed · bildeprikker»: inactive .35 (Lys rgba(30,79,92,.25)), active white (Lys the title colour).
                color: i == _side
                    ? (lys ? LysPalett.tittel : Colors.white)
                    : (lys ? const Color.fromRGBO(30, 79, 92, .25) : rgba(255, 255, 255, .35)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tilbudBody(BuildContext context) {
    final item = widget.item;
    final o = item.offer!;
    final lys = context.lys;
    final over = o.ended;
    final pris = FeedTilbud.prisOre(o);
    final foer = !over && o.showsBefore;
    final slutt = FeedTilbud.sluttLinje(o);
    final body = item.headline != null && item.caption.trim().isNotEmpty ? item.caption : null;
    final tittel = lys ? LysPalett.tittel : Colors.white;
    final sekundar = lys ? LysPalett.sekundar : const Color(0xFFDCE9EC);
    final struket = lys ? LysPalett.dempet : rgba(255, 255, 255, .62);
    const tabular = [FontFeature.tabularFigures()];
    final open = widget.store?.open ?? true;
    final lenke = item.productLink;
    final produkt = o.several ? null : lenke?.productId;

    // The product row's CTA: «Legg i kurven» for one product while the offer is
    // on and the shop open, «Se tilbudene» for several, the shop once the
    // offer is over or before it starts (never into the basket at a price
    // that is not on yet).
    final String ctaLabel;
    final bool primary;
    if (over || o.upcoming || (produkt != null && !open) || (produkt == null && !o.several)) {
      ctaLabel = UtforskCopy.a1_feed_cta_store;
      primary = false;
    } else if (o.several) {
      ctaLabel = UtforskCopy.a1_feed_tilbud_se;
      primary = false;
    } else {
      ctaLabel = UtforskCopy.a1_feed_tilbud_legg;
      primary = true;
    }
    final fra = o.several ? '${UtforskCopy.a1_feed_tilbud_fra} ' : '';
    final radNavn = o.several
        ? UtforskCopy.a1_feed_tilbud_produkter(o.productCount)
        : (o.title.trim().isNotEmpty ? o.title.trim() : item.title);
    final forste = item.mediaItems.where((m) => m.url != null && !m.isVideo).firstOrNull;

    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 12, 9, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _handlinger(context, merke: UtforskCopy.a1_feed_badge('tilbud', today: false)),
          const SizedBox(height: 6),
          _tittelRad(context),
          if (body != null) ...[
            const SizedBox(height: 3),
            Text(body, style: inter(13.5, weight: FontWeight.w500, height: 1.45, color: sekundar)),
          ],
          if (pris != null) ...[
            const SizedBox(height: 12),
            // `Innlegg · prisfelt`: fra · the price · the struck before-price · −21 %.
            Wrap(
              key: Key('a1_feed_tilbud_pris_${item.id}'),
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 9,
              runSpacing: 2,
              children: [
                if (o.several)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(UtforskCopy.a1_feed_tilbud_fra, style: inter(14, weight: FontWeight.w800, color: sekundar)),
                  ),
                Text(
                  FeedTilbud.kr(pris),
                  key: Key('a1_feed_tilbud_belop_${item.id}'),
                  style: jakarta(21, em: -.03, height: 1.05, color: tittel).copyWith(fontFeatures: tabular), // design 21/800
                ),
                if (foer)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      FeedTilbud.kr(o.referencePriceOre!),
                      key: Key('a1_feed_tilbud_foer_${item.id}'),
                      style: inter(13, weight: FontWeight.w700, color: struket).copyWith(
                        decoration: TextDecoration.lineThrough,
                        decorationColor: struket,
                        fontFeatures: tabular,
                      ),
                    ),
                  ),
                if (foer && o.showsPercent)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: CssBox(
                      key: Key('a1_feed_tilbud_pst_${item.id}'),
                      height: 20,
                      radius: BorderRadius.circular(999),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      bg: lys ? const [CssSolid(Color.fromRGBO(30, 79, 92, .1))] : [CssLinear(180, [rgba(92, 224, 184, .22), rgba(92, 224, 184, .08)])],
                      shadows: lys ? const [] : [CssShadow.inset(0, 0, 0, 1, rgba(92, 224, 184, .32))],
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          UtforskCopy.a1_feed_tilbud_prosent(o.percent!),
                          style: inter(11, weight: FontWeight.w800, color: lys ? LysPalett.fjord : const Color(0xFF7FF0CB)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (slutt != null) ...[
            const SizedBox(height: 6),
            Text(
              slutt,
              key: Key('a1_feed_tilbud_slutt_${item.id}'),
              style: inter(
                11.5,
                weight: FontWeight.w800,
                color: over ? (lys ? const Color(0xFF7A4F08) : const Color(0xFFF2C14E)) : sekundar,
              ),
            ),
          ],
          if (item.store != null || lenke != null) ...[
            const SizedBox(height: 12),
            // The product row, in the card's sunken panel.
            CssBox(
              key: Key('a1_feed_tilbud_rad_${item.id}'),
              radius: BorderRadius.circular(20),
              bg: lys ? const [CssSolid(LysPalett.dis)] : [CssLinear(180, [rgba(4, 18, 26, .24), rgba(4, 18, 26, .1)])],
              shadows: lys
                  ? const []
                  : [
                      CssShadow.inset(0, 2, 5, 0, rgba(0, 0, 0, .2)),
                      CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .06)),
                      CssShadow(0, 1, 0, 0, rgba(255, 255, 255, .1)),
                    ],
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(decoration: BoxDecoration(gradient: FeedPostCard.tintFor(item.category, video: false))),
                          if (forste != null && FeedPostCard.loadImages)
                            CachedNetworkImage(
                              memCacheWidth: 120,
                              imageUrl: BergenBilde.url(forste.url!, 120),
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          radNavn,
                          key: Key('a1_feed_tilbud_radnavn_${item.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: inter(13, weight: FontWeight.w800, color: tittel),
                        ),
                        if (pris != null)
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: '$fra${FeedTilbud.kr(pris)}'),
                                if (foer && !o.several)
                                  TextSpan(
                                    text: '  ${FeedTilbud.kr(o.referencePriceOre!)}',
                                    style: TextStyle(color: struket, decoration: TextDecoration.lineThrough, decorationColor: struket),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(12, weight: FontWeight.w700, color: sekundar).copyWith(fontFeatures: tabular),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _cta(label: ctaLabel, primary: primary, kompakt: true),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Like, share, report and the post's kind (shared by both variants).
  Widget _handlinger(BuildContext context, {required String merke}) {
    final item = widget.item;
    final lys = context.lys;
    return Row(
      children: [
        _likePill(),
        if (widget.showShare) ...[
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: UtforskCopy.a1_feed_share,
          child: Builder(
            builder: (anker) => LfPress(
            key: Key('a1_feed_share_${item.id}'),
            onTap: widget.onShare == null ? null : () => widget.onShare!(anker),
            dy: 1.5,
            scale: .96,
            ms: 140,
            child: CssBox(
              width: 34,
              height: 34,
              radius: BorderRadius.circular(17),
              // `.mk5j`: `--lys-dis`, no shadow in Lys; the icon `.mku` `#1E4F5C`.
              bg: lys ? const [CssSolid(LysPalett.dis)] : [CssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .07)])],
              shadows: lys ? const [] : _keyShadow,
              child: Center(child: feedIcon(FeedIcons.shareLaunch, 16, color: lys ? LysPalett.fjord : null)),
            ),
          ),
          ),
        ),
        ],
        if (widget.onReport != null) ...[
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: UtforskCopy.a1_feed_report,
            child: LfPress(
              key: Key('a1_feed_report_${item.id}'),
              onTap: widget.onReport,
              dy: 1.5,
              scale: .96,
              ms: 140,
              child: CssBox(
                width: 34,
                height: 34,
                radius: BorderRadius.circular(17),
                // Not in the design: drawn like «Del» (`.mk5j`, `.mku`) in Lys.
                bg: lys ? const [CssSolid(LysPalett.dis)] : [CssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .07)])],
                shadows: lys ? const [] : _keyShadow,
                child: Center(child: feedIcon(FeedIcons.flagLaunch, 16, color: lys ? LysPalett.fjord : null)),
              ),
            ),
          ),
        ],
        const SizedBox(width: 8),
        // Shrinks rather than overflow beside the three round buttons.
        // 29 Oct: a mint glass pill (24 high) instead of bare text.
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            // `.mk5k`: `--lys-mint-dis`, no shadow, `--lys-mint-tekst` in Lys.
            child: CssBox(
              height: 24,
              radius: BorderRadius.circular(999),
              bg: lys ? const [CssSolid(LysPalett.mintDis)] : [CssLinear(180, [rgba(92, 224, 184, .22), rgba(92, 224, 184, .08)])],
              shadows: lys
                  ? const []
                  : [
                      CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .24)),
                      CssShadow.inset(0, 0, 0, 1, rgba(92, 224, 184, .32)),
                      CssShadow(0, 2.5, 0, 0, rgba(4, 18, 26, .42)),
                    ],
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Text(
                  merke.toUpperCase(),
                  key: Key('a1_feed_merke_${item.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inter(10, weight: FontWeight.w800, em: .06, color: lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The title with its chevron; a tap opens what the post is about.
  Widget _tittelRad(BuildContext context) {
    final item = widget.item;
    final lys = context.lys;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            // `.mkb`: `--lys-tittel` in Lys.
            child: Text(item.title, style: jakarta(18, em: -0.02, height: 1.2, color: lys ? LysPalett.tittel : Colors.white)),
          ),
          if (!widget.detalj) ...[
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              // `.mk5l`: `rgba(30,79,92,0.5)` in Lys.
              child: feedIcon(FeedIcons.chevronLaunch, 16, color: lys ? const Color.fromRGBO(30, 79, 92, .5) : null),
            ),
          ],
        ],
      ),
    );
  }

  static const List<CssShadow> _keyShadow = [
    CssShadow.inset(0, 1, 0, 0, Color.fromRGBO(255, 255, 255, .32)),
    CssShadow.inset(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .12)),
    CssShadow(0, 2.5, 0, 0, Color.fromRGBO(6, 22, 30, .5)),
    CssShadow(0, 8, 12, -8, Color.fromRGBO(3, 16, 24, .8)),
  ];

  Widget _likePill() {
    final on = _liked;
    final lys = context.lys;
    return Semantics(
      button: true,
      selected: on,
      label: widget.showLikeCount ? UtforskCopy.a1_feed_likes(_likes) : UtforskCopy.a1_feed_like,
      child: LfPress(
        key: Key('a1_feed_like_${widget.item.id}'),
        onTap: widget.onLike,
        dy: 1.5,
        scale: .96,
        ms: 140,
        child: CssBox(
          height: 34,
          radius: BorderRadius.circular(17),
          padding: EdgeInsets.fromLTRB(9, 0, widget.showLikeCount ? 12 : 9, 0),
          // feedVals (L20095) `__aeLys`: `likBg` `--lys-glod-dis` / `--lys-dis`,
          // `likSh` a `rgba(166,58,18,.25)` ring / none.
          bg: [
            lys
                ? CssSolid(on ? LysPalett.glodDis : LysPalett.dis)
                : on
                ? const CssLinear(180, [Color(0xFFFF9466), Color(0xFFE95C2C)])
                : CssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .07)]),
          ],
          shadows: lys
              ? (on ? const [CssShadow(0, 0, 0, 1, Color.fromRGBO(166, 58, 18, .25))] : const [])
              : on
              ? [
                  CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .45)),
                  const CssShadow(0, 2.5, 0, 0, Color(0xFFA63A12)),
                  CssShadow(0, 8, 12, -6, rgba(3, 16, 24, .7)),
                ]
              : _keyShadow,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: _popScale,
                child: feedIcon(lys ? FeedIcons.heartLaunchLys(filled: on) : FeedIcons.heartLaunch(filled: on), 18),
              ),
              if (widget.showLikeCount) ...[
                const SizedBox(width: 6),
                Text(
                  '$_likes',
                  key: Key('a1_feed_like_count_${widget.item.id}'),
                  // `.mkb`: `--lys-tittel` in Lys.
                  style: inter(12.5, weight: FontWeight.w800, color: lys ? LysPalett.tittel : Colors.white).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static const LinearGradient _orange = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)],
    stops: [0, .56, 1],
  );

  Widget _cta({required String label, required bool primary, bool kompakt = false}) {
    // feedVals (L20099–20101) in Lys: the secondary CTA white with
    // `--lys-fjord` ink, a `--lys-kant-farge` border and the card shadow; the
    // primary's glow at .5.
    final lys = context.lys;
    final ink = lys && !primary ? LysPalett.fjord : Colors.white;
    return Semantics(
      button: true,
      label: label,
      child: LfPress(
        key: Key('a1_feed_cta_${widget.item.id}'),
        onTap: widget.onCta,
        dy: 2,
        scale: .98,
        ms: 160,
        child: CssBox(
          height: kompakt ? 40 : 44,
          radius: BorderRadius.circular(kompakt ? 20 : 22),
          padding: EdgeInsets.symmetric(horizontal: kompakt ? 14 : 20),
          bg: [
            primary
                ? const CssLinear(180, [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], [0, .56, 1])
                : lys
                ? const CssSolid(LysPalett.hvit)
                : CssLinear(180, [rgba(255, 255, 255, .18), rgba(255, 255, 255, .08)]),
          ],
          border: Border.all(color: primary ? rgba(255, 255, 255, .3) : (lys ? LysPalett.kantFarge : rgba(255, 255, 255, .22))),
          shadows: primary
              ? [
                  CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .45)),
                  CssShadow(0, 4, 0, 0, rgba(160, 60, 20, .55)),
                  CssShadow(0, 14, 24, -10, lys ? rgba(242, 109, 61, .5) : rgba(242, 109, 61, .8)),
                ]
              : lys
              ? LysPalett.kortskygge
              : [
                  CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .28)),
                  CssShadow(0, 3, 0, 0, rgba(4, 18, 26, .4)),
                  CssShadow(0, 12, 20, -14, rgba(4, 18, 26, .9)),
                ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (primary) ...[
                feedIcon(FeedIcons.bagLaunch, kompakt ? 15 : 16),
                SizedBox(width: kompakt ? 6 : 7),
              ],
              Text(label, maxLines: 1, style: inter(kompakt ? 13 : 14, weight: FontWeight.w800, color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}
