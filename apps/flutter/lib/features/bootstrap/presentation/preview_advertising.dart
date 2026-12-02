import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

final _shownEntryIds = <String>{};

class PreviewAdvertising extends StatefulWidget {
  const PreviewAdvertising({
    required this.child,
    required this.showBanner,
    super.key,
  });

  final Widget child;
  final bool showBanner;

  @override
  State<PreviewAdvertising> createState() => _PreviewAdvertisingState();
}

typedef _Ad = ({String id, String title, Uri image, Uri? link});

class _PreviewAdvertisingState extends State<PreviewAdvertising> {
  static const _url = String.fromEnvironment('PREVIEW_ADS_URL');
  static const _key = String.fromEnvironment('PREVIEW_ADS_KEY');
  SupabaseClient? _client;
  Timer? _entryTimer;
  Timer? _bannerTimer;
  Timer? _refreshTimer;
  _Ad? _entry;
  List<_Ad> _banners = [];
  int _index = 0;

  @override
  void initState() {
    super.initState();
    if (_url.isNotEmpty && _key.isNotEmpty) {
      _client = SupabaseClient(_url, _key);
      unawaited(_load(includeEntry: true));
      _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (widget.showBanner) unawaited(_load());
      });
      _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (widget.showBanner &&
            _banners.length > 1 &&
            !MediaQuery.disableAnimationsOf(context)) {
          setState(() => _index = (_index + 1) % _banners.length);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant PreviewAdvertising oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_client != null && widget.showBanner && !oldWidget.showBanner) {
      unawaited(_load());
    }
  }

  Uri? _safeUrl(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    return uri != null &&
            uri.scheme == 'https' &&
            uri.hasAuthority &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }

  int _bannerRequest = 0;

  Future<void> _load({bool includeEntry = false}) async {
    final request = ++_bannerRequest;
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final data = await _client!
          .from('app_ad_slides')
          .select('id,title,image_url,link_url,slot_key')
          .eq('is_active', true)
          .inFilter('slot_key', [if (includeEntry) 'app_entry', 'settings_top'])
          .or('starts_at.is.null,starts_at.lte.$now')
          .or('ends_at.is.null,ends_at.gt.$now')
          .order('sort_order')
          .limit(24)
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      _Ad? entry;
      final banners = <_Ad>[];
      for (final row in data) {
        final image = _safeUrl(row['image_url']);
        final id = row['id'];
        if (image == null || id is! String) continue;
        final ad = (
          id: id,
          title: row['title'] as String? ?? 'إعلان',
          image: image,
          link: _safeUrl(row['link_url']),
        );
        if (row['slot_key'] == 'app_entry') {
          if (!_shownEntryIds.contains(id)) entry ??= ad;
        } else {
          banners.add(ad);
        }
      }
      if (request == _bannerRequest) {
        final currentId = _banners.isEmpty ? null : _banners[_index].id;
        final newIndex = banners.indexWhere((ad) => ad.id == currentId);
        setState(() {
          _banners = banners;
          _index = newIndex < 0 ? 0 : newIndex;
        });
      }
      if (entry == null) return;
      var failed = false;
      await precacheImage(
        NetworkImage(entry.image.toString()),
        context,
        onError: (_, _) => failed = true,
      ).timeout(const Duration(seconds: 4));
      if (mounted && !failed && _shownEntryIds.add(entry.id)) {
        setState(() => _entry = entry);
        _entryTimer = Timer(const Duration(seconds: 4), _dismiss);
      }
    } on Exception {
      // The local ledger keeps operating when advertisements are unavailable.
    }
  }

  void _dismiss() {
    _entryTimer?.cancel();
    if (mounted) setState(() => _entry = null);
  }

  @override
  void dispose() {
    _entryTimer?.cancel();
    _bannerTimer?.cancel();
    _refreshTimer?.cancel();
    unawaited(_client?.dispose());
    super.dispose();
  }

  Widget _image(_Ad ad, {required double height}) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: ad.link == null
          ? null
          : () => launchUrl(ad.link!, mode: LaunchMode.externalApplication),
      child: Image.network(
        ad.image.toString(),
        key: ValueKey(ad.id),
        semanticLabel: ad.title,
        width: double.infinity,
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Column(
        children: [
          if (widget.showBanner && _banners.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 350),
                child: _image(_banners[_index], height: 72),
              ),
            ),
          Expanded(child: widget.child),
        ],
      ),
      if (_entry != null)
        Positioned(
          top: 8,
          left: 12,
          right: 12,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Card(
                elevation: 8,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('إعلان'),
                          IconButton(
                            tooltip: 'إغلاق الإعلان',
                            onPressed: _dismiss,
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      _image(_entry!, height: 150),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
