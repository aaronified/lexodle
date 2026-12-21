import 'word_cache.dart';

/// The web keeps no Wiktionary entries between visits: it looks them up again
/// (the lookups of one visit are still shared in memory).
WordCacheStorage? defaultWordCacheStorage() => null;
