/// Name/path based signals that are too broad for the generic normalizer.
///
/// The indexer never reads the video stream: every decision here comes from
/// the path, the filename, the release group and the audio language already
/// extracted by [NameNormalizer]. The rules are deliberately conservative:
/// a false positive sends a normal movie to the adult or camera shelf, which
/// is worse than leaving it in the review queue.
class ContentClassifier {
  ContentClassifier._();

  static final _adult = RegExp(
    r'(^|[/\\\s._-])(?:porn|porno|xxx|adult|adulte|hentai|onlyfans|'
    r'brazzers|pornhub|xvideos|xhamster|xnxx|rule34|nsfw|erotic|erotique)'
    r'(?=$|[/\\\s._-])|18\+',
    caseSensitive: false,
  );

  static final _animeFolders = <String>{
    'anime',
    'animes',
    'animé',
    'animés',
    'japanimation',
    'manga',
    'mangas',
    'manga video',
    'manga videos',
  };

  static final _animeGroups = RegExp(
    r'(^|[/\\\s._\[\]-])(?:subsplease|erai[- ]?raws|horriblesubs|judas|'
    r'bakedfish|tsundere[- ]?raws|kawaiika[- ]?raws|moozzi2|sokudo|varyg|'
    r'yameii|ohys[- ]?raws|anime[- ]?time|dame[- ]?desu|nanami|commie|doki|'
    r'kametsu|asw)(?=$|[/\\\s._\[\]-])',
    caseSensitive: false,
  );

  static final _japanese = RegExp(
    r'^(?:jp|jap|japanese|japonais|ja)$',
    caseSensitive: false,
  );

  static final _movieFolders = <String>{
    'movie',
    'movies',
    'film',
    'films',
    'cinema',
    'cinéma',
  };

  static bool isAdult(String path) => _adult.hasMatch(path);

  static bool isMoviePath(String path) {
    final parts = path
        .split(RegExp(r'[/\\]'))
        .map((part) => part.trim().toLowerCase());
    return parts.any(_movieFolders.contains);
  }

  static bool isAnime(
    String path, {
    String? releaseGroup,
    String? language,
    bool hasEpisode = false,
  }) {
    final lower = path.toLowerCase();
    final parts = lower
        .split(RegExp(r'[/\\]'))
        .map((part) => part.trim())
        .toSet();
    if (parts.any(_animeFolders.contains)) return true;
    if (releaseGroup != null && _animeGroups.hasMatch(releaseGroup)) {
      return true;
    }
    if (_animeGroups.hasMatch(lower)) return true;
    // Japanese audio plus an episode marker is a strong anime signal. Without
    // an episode, a Japanese-language movie stays a movie.
    return hasEpisode && language != null && _japanese.hasMatch(language);
  }

  /// A readable fallback title for an adult clip. Tags such as `[site]` and
  /// separators are removed; the remaining filename is better than "Adulte"
  /// for the user's own files.
  static String adultTitle(String path) {
    final base = path.split(RegExp(r'[/\\]')).last;
    var stem = base.replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '');
    stem = stem
        .replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'[._]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (stem.isEmpty) return 'Adulte';
    return stem[0].toUpperCase() + stem.substring(1);
  }
}
