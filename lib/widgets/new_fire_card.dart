import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../alerts/fire_on_screen.dart';
import '../api/api_client.dart';
import '../api/push_service.dart';
import '../i18n/i18n.dart';
import '../models/area_view.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart' show AreaPlace, Cautions, cardPlace;
import 'design.dart';
import 'map_cards.dart' show MapPlaceCard;
import 'map_flight.dart';
import 'map_glass.dart';
import 'photo_viewer.dart';
import 'row_origin.dart';
import 'skeleton.dart';
import 'toast.dart';
import 'you_are_here.dart';

/// A fire that comes in while a crew has its map open (v2.0.9; 25 Dec 2026:
/// "the map will go on that incident with a popping up of the information
/// with the image of it"; for coordinators and responders, "Yes, on their
/// open map"). The map glides to it, and a card comes up with its photo, its
/// place and what the citizen wrote.
///
/// While the person is at work on the map ([busyFor] since they last moved
/// it, or a drawer is open over it) the map stays put and the card offers
/// "Show on map". Several come one after the other, the newest first. None
/// comes up while they are on the way to a fire or at one ([onRun]), nor for
/// one that came while another page or tab was in front: that one has been
/// told of already, and is on the map. A fire of another city is news from
/// when it alerts this station (v2.0.13).
class NewFireLayer extends StatefulWidget {
  const NewFireLayer({
    super.key,
    required this.areas,
    required this.onRun,
    required this.api,
    required this.map,
    required this.follow,
    required this.cover,
    required this.actionFor,
    required this.onOpen,
    this.onShown,
  });

  /// The live fires this crew sees, newest first; null until they are read.
  /// Each of them has rung for it, but for those [AreaView.elsewhere].
  final List<AreaView>? areas;
  final bool onRun;
  final ApiClient api;
  final MapController map;
  final MapFollow follow;

  /// How much of the map its drawer covers.
  final ValueListenable<double> cover;

  /// The button's word: the one the crew's own list has for this fire.
  final String Function(AreaView fire) actionFor;
  final void Function(AreaView fire) onOpen;

  /// The fire on the card, to mark on the map; null when it has gone.
  final ValueChanged<String?>? onShown;

  static const Duration busyFor = Duration(seconds: 30);

  /// The most the card takes of a tablet.
  static const double _widest = 480;

  /// The time, for tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  @override
  State<NewFireLayer> createState() => _NewFireLayerState();
}

/// A fire's photo and what was written with it, and how many reports there
/// were when they were read.
typedef _Told = ({String? photo, String? words, int reports});

class _NewFireLayerState extends State<NewFireLayer>
    with TickerProviderStateMixin, ShowsFire {
  late final MapFlight _flight = MapFlight(this);
  final GlobalKey _card = GlobalKey();
  StreamSubscription<MapEvent>? _moves;

  /// Every fire seen so far; null until the list was read once.
  Set<String>? _known;

  /// The new ones, the one on the card first.
  List<String> _fires = const [];

  /// The map went to the one on the card.
  bool _there = false;
  DateTime? _touched;
  String? _said;

  final Map<String, _Told> _told = {};
  final Set<String> _asking = {};

  /// The fire as it was listed when its reports were last asked for: a read
  /// that failed waits for the list to be read again.
  final Map<String, AreaView> _askedOf = {};
  final Set<String> _failed = {};

  /// How often a fire's reports came without a photo, and when last.
  final Map<String, ({int times, DateTime at})> _bare = {};

  @override
  String? get fireShown => _fires.firstOrNull;

  /// The card says that there is a fire; anything more about it does not
  /// stand there.
  @override
  bool onFireNews(FireNews news) => const {
    'incident_new',
    'incident_routed',
    'incident_reminder',
  }.contains(news.type);

  @override
  void initState() {
    super.initState();
    _moves = widget.map.mapEventStream.listen((event) {
      if (!MapFlight.byHand(event)) return;
      _touch();
      // From somewhere else the card leads back to its fire.
      if (_there) setState(() => _there = false);
    });
    widget.follow.addListener(_followed);
    _look();
  }

  @override
  void didUpdateWidget(NewFireLayer old) {
    super.didUpdateWidget(old);
    if (old.follow != widget.follow) {
      old.follow.removeListener(_followed);
      widget.follow.addListener(_followed);
    }
    _look();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Back on the map: a fire that was opened meanwhile is no news any more.
    TickerMode.valuesOf(context);
    _keep((id) => !ShowsFire.wasShown(id));
  }

  @override
  void dispose() {
    unawaited(_moves?.cancel());
    widget.follow.removeListener(_followed);
    _flight.dispose();
    super.dispose();
  }

  void _touch() => _touched = NewFireLayer.now();

  /// They asked for themselves on the map.
  void _followed() {
    if (widget.follow.mode != FollowMode.free) _touch();
  }

  bool get _inFront =>
      TickerMode.getValuesNotifier(context).value.enabled && !widget.onRun;

  bool get _busy {
    final touched = _touched;
    return touched != null &&
            NewFireLayer.now().difference(touched) < NewFireLayer.busyFor ||
        ModalRoute.isCurrentOf(context) == false;
  }

  AreaView? get _up {
    final id = _fires.firstOrNull;
    return id == null
        ? null
        : widget.areas?.where((a) => a.id == id).firstOrNull;
  }

  /// The list was read, or read again.
  void _look() {
    final areas = widget.areas?.where((a) => !a.elsewhere);
    if (areas == null) return;
    final known = _known;
    _known = {...?known, for (final a in areas) a.id};
    if (widget.onRun) return _keep((_) => false);
    _keep(areas.map((a) => a.id).toSet().contains);

    final fresh = [
      if (known != null && _inFront)
        for (final a in areas)
          if (!known.contains(a.id) &&
              !ShowsFire.wasShown(a.id) &&
              a.centre != null)
            a.id,
    ];
    if (fresh.isNotEmpty) {
      _fires = [...fresh, ..._fires];
      _show(go: !_busy);
    } else if (_up case final fire?) {
      _ask(fire);
    }
  }

  /// Leaves only the fires that are [still] news.
  void _keep(bool Function(String id) still) {
    if (_fires.every(still)) return;
    final first = _fires.first;
    _fires = _fires.where(still).toList();
    if (_fires.firstOrNull != first) _show(go: false);
  }

  /// The first of [_fires] comes up; the map goes there if it is to [go].
  void _show({required bool go}) {
    final fire = _up;
    _there = go;
    if (fire != null) _ask(fire);
    // Once this frame has drawn the card, which the map is to keep clear of.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = _fires.firstOrNull;
      if (id != _said) {
        _said = id;
        widget.onShown?.call(id);
      }
      if (fire == null || id != fire.id) return;
      // What the alert said stands on the card.
      PushService.messengerKey.currentState?.dropAlert(fire.id);
      if (go) _go(fire);
    });
  }

  /// To the middle of what the cards over the map and the drawer leave of it.
  void _go(AreaView fire) {
    final at = fire.centre;
    if (at == null) return;
    final size = MediaQuery.sizeOf(context);
    final lower = widget.follow.makeRoom?.call() ?? widget.cover.value;
    final card = _card.currentContext?.size ?? Size.zero;
    final beside = _beside(size);
    // The words are still on their way: the card grows by them.
    final growing = _told[fire.id] == null ? NewFireCard.wordsOf(context) : 0;
    final covered = beside ? lower : math.max(lower, card.height + growing);
    final top = _topOf(context, beside: beside);
    widget.follow.release();
    try {
      unawaited(
        _flight.to(
          widget.map,
          at,
          widget.map.camera.zoom.clamp(16.0, 17.5),
          offset: Offset(beside ? card.width / 2 : 0, (top - covered) / 2),
          still: Motion.of(context).reduced,
        ),
      );
    } catch (_) {
      // The map is not drawn yet: it opens where it always does.
    }
  }

  /// Where the map shows from: under the chips, and under the place card
  /// unless the fire is beside it.
  static double _topOf(BuildContext context, {required bool beside}) =>
      MediaQuery.paddingOf(context).top +
      64 +
      (beside ? 0 : MapPlaceCard.heightOf(context) + 10);

  /// On a phone on its side the card stands beside what is left of the map.
  static bool _beside(Size size) =>
      size.height < 560 && size.width > size.height;

  /// A photo is stored beside its alarm and may come after it (backend
  /// v1.12.74): looked for four times more, each after twice as long.
  bool _mayFollow(String id) {
    final bare = _bare[id];
    return bare != null &&
        bare.times < 5 &&
        NewFireLayer.now().difference(bare.at) >=
            const Duration(seconds: 8) * math.pow(2, bare.times - 1);
  }

  /// The photo and the words, from the fire's reports. Asked for again when
  /// more came in, when it failed, and a few times while there is no photo.
  Future<void> _ask(AreaView fire) async {
    final id = fire.id;
    if (_told[id]?.reports == fire.reports && !_mayFollow(id) ||
        identical(_askedOf[id], fire) ||
        !_asking.add(id)) {
      return;
    }
    _askedOf[id] = fire;
    try {
      final reports = (await widget.api.getIncidentReports(
        id,
      )).cast<Map<String, dynamic>>();
      String? wordsOf(Map<String, dynamic> r) {
        final words = (r['notes'] as String?)?.trim();
        return words == null || words.isEmpty ? null : words;
      }

      final seen = reports.where((r) => r['photo_url'] is String).firstOrNull;
      _told[id] = (
        photo: seen?['photo_url'] as String?,
        words:
            (seen == null ? null : wordsOf(seen)) ??
            reports.map(wordsOf).nonNulls.firstOrNull,
        reports: fire.reports,
      );
      if (seen != null) {
        _bare.remove(id);
      } else {
        final times = (_bare[id]?.times ?? 0) + 1;
        _bare[id] = (times: times, at: NewFireLayer.now());
      }
    } catch (_) {
      _failed.add(id);
    } finally {
      _asking.remove(id);
      if (mounted) setState(() {});
    }
  }

  void _next() => setState(() {
    _fires = _fires.skip(1).toList();
    _show(go: true);
  });

  void _close() => setState(() {
    _fires = const [];
    _show(go: false);
  });

  void _open(AreaView fire) {
    setState(() {
      _fires = _fires.where((id) => id != fire.id).toList();
      _show(go: false);
    });
    widget.onOpen(fire);
  }

  @override
  Widget build(BuildContext context) {
    final fire = _up;
    final size = MediaQuery.sizeOf(context);
    final motion = Motion.of(context);
    final told = fire == null ? null : _told[fire.id];
    final beside = _beside(size);
    final widest =
        2 * _margin +
        (beside ? math.min(size.width / 2, 400) : NewFireLayer._widest);
    final inset = MediaQuery.paddingOf(context);
    return Padding(
      // However large the text, the fire has its place above the card: a
      // marker is 44 px.
      padding: EdgeInsets.only(
        top: beside
            ? inset.top + 8
            : math.max(
                inset.top + 8,
                math.min(
                  _topOf(context, beside: beside) + 52,
                  size.height - inset.bottom - 248,
                ),
              ),
      ),
      child: Align(
        alignment: beside
            ? AlignmentDirectional.bottomStart
            : Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widest),
          child: Listener(
            onPointerDown: (_) => _touch(),
            child: AnimatedSwitcher(
              key: _card,
              duration: motion.reduced ? motion.state : motion.sheetIn,
              reverseDuration: motion.reduced ? motion.state : motion.sheetOut,
              switchInCurve: Motion.enter,
              switchOutCurve: Motion.exit,
              transitionBuilder: (child, shown) => FadeTransition(
                opacity: shown,
                child: motion.reduced
                    ? child
                    : SlideTransition(
                        position: Tween(
                          begin: const Offset(0, 0.3),
                          end: Offset.zero,
                        ).animate(shown),
                        // It came up under a finger on its way to something
                        // else: that tap is not for the card.
                        child: AnimatedBuilder(
                          animation: shown,
                          builder: (_, child) => IgnorePointer(
                            ignoring: shown.value < 1,
                            child: child,
                          ),
                          child: child,
                        ),
                      ),
              ),
              layoutBuilder: (now, before) => Stack(
                alignment: Alignment.bottomCenter,
                children: [...before, ?now],
              ),
              child: fire == null
                  ? const SizedBox.shrink()
                  : _Ground(
                      key: ValueKey(fire.id),
                      // On a phone the card is as wide as the drawer.
                      veiled: size.width < widest,
                      child: NewFireCard(
                        fire: fire,
                        photo: told?.photo,
                        words: told?.words,
                        reading: told == null && !_failed.contains(fire.id),
                        more: _fires.length - 1,
                        compact: beside,
                        action: widget.actionFor(fire),
                        onOpen: () => _open(fire),
                        onShow: _there
                            ? null
                            : () => setState(() => _show(go: true)),
                        onNext: _next,
                        onClose: _close,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What is around the card. [veiled], the drawer's list fades out behind it,
/// so that no slivers of its rows show at the card's edges.
class _Ground extends StatelessWidget {
  const _Ground({super.key, required this.veiled, required this.child});

  final bool veiled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The drawer's own colour, nothing showing through.
    final ground = MapGlass.strong(context).withValues(alpha: 1);
    final card = Padding(
      padding: EdgeInsets.fromLTRB(
        _margin,
        0,
        _margin,
        MediaQuery.paddingOf(context).bottom + 8,
      ),
      child: child,
    );
    if (!veiled) return card;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ground.withValues(alpha: 0), ground],
          stops: const [0, 0.35],
        ),
      ),
      child: card,
    );
  }
}

/// Between the card and the sides of the screen.
const double _margin = 16;

/// The card itself: what came in, and where to go from it.
class NewFireCard extends StatelessWidget {
  const NewFireCard({
    super.key,
    required this.fire,
    required this.action,
    required this.onOpen,
    required this.onClose,
    this.photo,
    this.words,
    this.reading = false,
    this.more = 0,
    this.compact = false,
    this.onShow,
    this.onNext,
  });

  final AreaView fire;
  final String? photo;

  /// What the citizen wrote.
  final String? words;

  /// The photo is being asked for.
  final bool reading;

  /// How many other new fires there are.
  final int more;

  /// Little height to be had: the words go beside the photo.
  final bool compact;
  final String action;
  final VoidCallback onOpen;

  /// Null once the map is there.
  final VoidCallback? onShow;
  final VoidCallback? onNext;
  final VoidCallback onClose;

  static const double _photo = 96;
  static const double _photoSmall = 84;
  static const double _photoLeast = 60;

  /// What two lines of words add to its height.
  static double wordsOf(BuildContext context) {
    final style = context.type.bodySm;
    return 10 +
        2 *
            MediaQuery.textScalerOf(context).scale(style.fontSize!) *
            style.height!;
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final type = context.type;
    final at = fire.reportedAt;
    final shape = BorderRadius.circular(AppRadius.panel);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: pal.surface,
          borderRadius: shape,
          border: Border.all(color: pal.selectedEdge, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: pal.isLight ? 0.18 : 0.5),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        // Buttons' ripples on the card, not under it.
        child: Material(
          type: MaterialType.transparency,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 4, 0),
                child: Row(
                  children: [
                    AppIcon(
                      AppIcons.localFireDepartment,
                      size: 16,
                      color: pal.accentInk,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Eyebrow(t('New fire'), color: pal.accentInk),
                    ),
                    IconButton(
                      tooltip: t('Close'),
                      constraints: const BoxConstraints.tightFor(
                        width: 44,
                        height: 44,
                      ),
                      padding: EdgeInsets.zero,
                      icon: AppIcon(AppIcons.close, size: 20, color: pal.label),
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              // On a low screen, or with large text, this part scrolls and
              // the buttons stay.
              Flexible(
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Photo(
                            photo,
                            size: !compact
                                ? _photo
                                : more > 0
                                ? _photoLeast
                                : _photoSmall,
                            reading: reading,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AreaPlace(
                                  area: fire,
                                  builder: (context, place) => Text(
                                    cardPlace(fire, place),
                                    maxLines: 5,
                                    overflow: TextOverflow.ellipsis,
                                    style: type.listTitle,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (at != null) clockText(at),
                                    fire.reports == 1
                                        ? t('1 report')
                                        : t('{n} reports', {'n': fire.reports}),
                                  ].join(' · '),
                                  style: type.bodySm,
                                ),
                                Cautions(
                                  fire,
                                  padding: const EdgeInsets.only(top: 4),
                                ),
                                if (compact && more == 0)
                                  _said(context, lines: 1, gap: 4),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!compact) _said(context, lines: 2, gap: 10),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  compact ? 10 : 14,
                  16,
                  more > 0 ? 0 : (compact ? 12 : 16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        action,
                        height: 48,
                        // The page grows out of the card.
                        onPressed: () {
                          RowOrigin.mark(context, radius: AppRadius.panel);
                          onOpen();
                        },
                      ),
                    ),
                    if (onShow case final show?) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppButton.secondary(
                          t('Show on map'),
                          height: 48,
                          onPressed: show,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (more > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          more == 1
                              ? t('1 more new fire')
                              : t('{n} more new fires', {'n': more}),
                          style: type.bodySm.copyWith(color: pal.textSoft),
                        ),
                      ),
                      TextLink(t('Next'), padding: 12, onTap: onNext ?? () {}),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// What the citizen wrote. It comes a moment after the card.
  Widget _said(
    BuildContext context, {
    required int lines,
    required double gap,
  }) => AnimatedSize(
    duration: Motion.of(context).state,
    curve: Motion.standard,
    alignment: Alignment.topCenter,
    child: words == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: EdgeInsets.only(top: gap),
            child: Text(
              '“$words”',
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: context.type.bodySm.copyWith(color: context.pal.textSoft),
            ),
          ),
  );
}

/// The report's photo, enlarged by a tap; a shimmer until it is here, and a
/// flame for a fire that has none.
class _Photo extends StatelessWidget {
  const _Photo(this.url, {required this.size, required this.reading});

  final String? url;
  final double size;
  final bool reading;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final url = this.url;
    Widget plate(IconData icon) => ColoredBox(
      color: pal.inputBg,
      child: Center(child: AppIcon(icon, size: 28, color: pal.label)),
    );
    final Widget what = switch (url) {
      null when reading => _waiting,
      null => ExcludeSemantics(child: plate(AppIcons.localFireDepartment)),
      _ => Image.network(
        url,
        fit: BoxFit.cover,
        semanticLabel: t('Report photo'),
        // Sharp for a photo taken either way round.
        cacheWidth: (size * 1.4 * MediaQuery.devicePixelRatioOf(context))
            .round(),
        frameBuilder: (context, image, frame, atOnce) =>
            atOnce || frame != null ? image : _waiting,
        errorBuilder: (_, _, _) => plate(AppIcons.brokenImage),
      ),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? what
            : Semantics(
                button: true,
                child: GestureDetector(
                  onTap: () =>
                      openPhoto(context, url, label: t('Report photo')),
                  child: SizedBox.expand(child: what),
                ),
              ),
      ),
    );
  }

  Widget get _waiting => SkeletonShimmer(
    child: SkeletonBar(width: size, height: size, radius: 0),
  );
}
