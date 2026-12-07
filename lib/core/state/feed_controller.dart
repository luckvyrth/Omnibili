import 'package:flutter/foundation.dart';

import '../models/video_item.dart';
import '../network/bili_api_service.dart';

typedef FeedPageLoader = Future<ApiResult<List<OmniVideoItem>>> Function(
  String? cursor,
);

/// Generic paginated feed controller shared by all 6 desktop video lists.
///
/// Uses a monotonic [_requestToken] to discard stale async responses after a
/// [refresh] or [reset], and guards notifications after [dispose].
class FeedController extends ChangeNotifier {
  final FeedPageLoader _loader;

  final List<OmniVideoItem> _items = <OmniVideoItem>[];
  String? _nextCursor;
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasLoadedOnce = false;
  bool _requiresLogin = false;
  String? _errorMessage;

  int _requestToken = 0;
  bool _isDisposed = false;

  FeedController(this._loader);

  List<OmniVideoItem> get items => List<OmniVideoItem>.unmodifiable(_items);
  bool get hasMore => _hasMore;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get requiresLogin => _requiresLogin;
  String? get errorMessage => _errorMessage;

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Loads the first page if this controller has not loaded yet.
  Future<void> ensureLoaded() async {
    if (_hasLoadedOnce || _isLoading) return;
    await refresh();
  }

  /// Clears existing items and fetches the first page.
  Future<void> refresh() async {
    final token = ++_requestToken;
    _isLoading = true;
    _isLoadingMore = false;
    _errorMessage = null;
    _requiresLogin = false;
    _safeNotify();

    final result = await _loader(null);
    if (_isDisposed || token != _requestToken) return;

    _isLoading = false;
    _hasLoadedOnce = true;

    switch (result) {
      case ApiSuccess<List<OmniVideoItem>>(
          :final data,
          :final nextCursor,
          :final hasMore,
        ):
        _items
          ..clear()
          ..addAll(data);
        _nextCursor = nextCursor;
        _hasMore = hasMore;
      case ApiFailure<List<OmniVideoItem>>(
          :final message,
          :final requiresLogin,
        ):
        _errorMessage = message;
        _requiresLogin = requiresLogin;
    }
    _safeNotify();
  }

  /// Fetches the next page if available and not already loading.
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;

    final token = _requestToken;
    _isLoadingMore = true;
    _safeNotify();

    final result = await _loader(_nextCursor);
    if (_isDisposed || token != _requestToken) return;

    _isLoadingMore = false;
    switch (result) {
      case ApiSuccess<List<OmniVideoItem>>(
          :final data,
          :final nextCursor,
          :final hasMore,
        ):
        _items.addAll(data);
        _nextCursor = nextCursor;
        _hasMore = hasMore;
      case ApiFailure<List<OmniVideoItem>>(:final message):
        _errorMessage = message;
    }
    _safeNotify();
  }

  /// Removes items matching [test] optimistically (e.g. after delete).
  void removeWhere(bool Function(OmniVideoItem item) test) {
    final before = _items.length;
    _items.removeWhere(test);
    if (_items.length != before) {
      _safeNotify();
    }
  }

  /// Resets the controller to an empty idle state (e.g. on logout or query change).
  void reset() {
    _requestToken++;
    _items.clear();
    _nextCursor = null;
    _hasMore = false;
    _isLoading = false;
    _isLoadingMore = false;
    _hasLoadedOnce = false;
    _requiresLogin = false;
    _errorMessage = null;
    _safeNotify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
