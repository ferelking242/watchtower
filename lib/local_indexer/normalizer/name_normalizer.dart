import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/normalizer/canonical_key.dart';
import 'package:watchtower/local_indexer/normalizer/content_classifier.dart';
import 'package:watchtower/local_indexer/normalizer/episode_detector.dart';
import 'package:watchtower/local_indexer/normalizer/language_detector.dart';
import 'package:watchtower/local_indexer/normalizer/noise_remover.dart';
import 'package:watchtower/local_indexer/normalizer/quality_detector.dart';
import 'package:watchtower/local_indexer/normalizer/social_source.dart';
import 'package:watchtower/local_indexer/normalizer/tokenizer.dart';

/// Résultat complet de l'analyse d'un nom de fichier.
class NormalizeResult {
  final String title;
  final String canonicalKey;
  final LocalMediaKind kind;
  final int? season;
  final int? episode;
  final int? chapter;
  final int? volume;
  final int? part;
  final String? quality;
  final String? codec;
  final String? audioCodec;
  final String? language;
  final String? releaseGroup;
  final double confidence;

  /// Music only: artist parsed from "Artist - Title" or the parent folder.
  final String? artist;

  /// Music only: album parsed from the parent folder.
  final String? album;

  const NormalizeResult({
    required this.title,
    required this.canonicalKey,
    required this.kind,
    this.season,
    this.episode,
    this.chapter,
    this.volume,
    this.part,
    this.quality,
    this.codec,
    this.audioCodec,
    this.language,
    this.releaseGroup,
    required this.confidence,
    this.artist,
    this.album,
  });

  @override
  String toString() =>
      'NormalizeResult('
      'title=$title, key=$canonicalKey, kind=$kind, '
      'S${season}E$episode, Ch$chapter, '
      'q=$quality, codec=$codec, lang=$language, '
      'conf=${confidence.toStringAsFixed(2)}'
      ')';
}

/// Orchestrateur principal du pipeline de normalisation.
///
/// Pipeline :
///   1. Tokenisation
///   2. Extraction du groupe de release
///   3. Suppression du bruit
///   4. Détection épisode/saison/chapitre
///   5. Détection langue
///   6. Détection qualité/codec
///   7. Extraction du titre (tokens restants)
///   8. Génération de la clé canonique
///   9. Calcul du score de confiance
///   10. Détermination du type de média
class NameNormalizer {
  // Groupes de release courants (souvent dans [brackets])
  static final _releaseGroupPattern = RegExp(
    r'^\[([A-Za-z0-9][A-Za-z0-9\-_]{1,24})\]$',
  );

  static const videoExtensions = {
    '.mkv', '.mp4', '.avi', '.mov', '.flv', '.wmv', '.mpeg', '.mpg', '.ts',
    '.m2ts', '.mts', '.m4v', '.webm', '.3gp',
  };

  static final _screenRecording = RegExp(
    r'screen[ _-]?record(?:ing)?',
    caseSensitive: false,
  );

  static final _opaqueClipName = RegExp(
    r'^[a-f0-9]{20,}(?:[_\-]\d{10,13})?$',
    caseSensitive: false,
  );

  /// Analyse un nom de fichier complet (basename avec extension) et retourne
  /// les métadonnées structurées.
  ///
  /// [tagTitle], [tagArtist] and [tagAlbum] are the tags the platform read
  /// from the file itself. When present they win over the filename: a track
  /// tagged "Bohemian Rhapsody" by "Queen" must not be titled after whatever
  /// "01 - queen_bohemian_rhapsody_remaster.mp3" happens to parse into.
  static NormalizeResult normalize(
    String filename, {
    String? tagTitle,
    String? tagArtist,
    String? tagAlbum,
  }) {
    // Social clips are not movies or episodes. Detect the source folder first:
    // parsing "video_987.mp4" as an episode would put it in a fake series.
    if (videoExtensions.contains(_extension(filename).toLowerCase())) {
      // Adult titles must not be sent to TMDB/AniList and must not inherit a
      // fake season/episode from an age or site token. Detect them before the
      // social and episode parsers.
      if (ContentClassifier.isAdult(filename)) {
        final title = ContentClassifier.adultTitle(filename);
        return NormalizeResult(
          title: title,
          canonicalKey: 'adult:${CanonicalKey.generate(title)}',
          kind: LocalMediaKind.adult,
          confidence: 0.8,
        );
      }
      final social = SocialSource.detect(filename);
      if (social != null) {
        // Camera exports are often an opaque id plus an epoch:
        // "01f1…_1763215919452.mp4". A readable date beats a hash on the card.
        if (social == SocialSource.camera && _isOpaqueClip(filename)) {
          return NormalizeResult(
            title: _opaqueClipTitle(filename),
            canonicalKey: social.canonicalKey,
            kind: LocalMediaKind.social,
            confidence: 0.3,
          );
        }
        return NormalizeResult(
          title: SocialSource.clipTitle(social, filename),
          canonicalKey: social.canonicalKey,
          kind: LocalMediaKind.social,
          confidence: 0.9,
        );
      }
      // A screen recording without an app name is a clip, not a series. Its
      // timestamp otherwise becomes an episode number in the thousands.
      if (_screenRecording.hasMatch(_stem(filename).toLowerCase())) {
        final title = _screenRecordingTitle(filename);
        return NormalizeResult(
          title: title,
          canonicalKey: SocialSource.camera.canonicalKey,
          kind: LocalMediaKind.social,
          confidence: 0.4,
        );
      }
      // Camera and messenger exports are often an opaque id plus an epoch:
      // "01f1…_1763215919452.mp4". A readable date beats a hash on the card.
      if (_isOpaqueClip(filename)) {
        final title = _opaqueClipTitle(filename);
        return NormalizeResult(
          title: title,
          canonicalKey: SocialSource.camera.canonicalKey,
          kind: LocalMediaKind.social,
          confidence: 0.3,
        );
      }
    }

    // ── 1. Tokenisation ────────────────────────────────────────────────────
    final tokens = Tokenizer.tokenize(filename);

    // ── 2. Extraction du groupe de release ────────────────────────────────
    String? releaseGroup;
    final Set<int> groupIndices = {};
    for (var i = 0; i < tokens.length; i++) {
      final m = _releaseGroupPattern.firstMatch(tokens[i]);
      if (m != null) {
        releaseGroup = m.group(1);
        groupIndices.add(i);
        break; // on ne prend que le premier bracket
      }
    }

    // ── 3. Détection qualité ──────────────────────────────────────────────
    final quality = QualityDetector.detect(tokens);

    // ── 4. Détection langue ───────────────────────────────────────────────
    final lang = LanguageDetector.detect(tokens);

    // ── 5. Détection épisode/chapitre ─────────────────────────────────────
    final episode = EpisodeDetector.detect(tokens);

    // ── 5b. Groupe de release collé par un tiret ──────────────────────────
    // "...x265-GROUP" est tokenisé en "x265", "GROUP" (le tiret est un
    // séparateur) : le groupe n'apparaît donc pas dans un bloc [..]. On ne le
    // retire que si le token précédent est déjà reconnu comme métadonnée
    // (qualité, codec, langue…) ou comme bruit, afin de ne pas amputer un
    // titre légitime contenant un tiret ("Spider-Man").
    if (releaseGroup == null && tokens.length >= 2) {
      final lastIndex = tokens.length - 1;
      final prevIndex = lastIndex - 1;
      final last = tokens[lastIndex];
      // A title after an episode marker ("S01E01 - Pilot") is not a release
      // group: only a token that follows a quality/language/noise tag is.
      final precededByMetadata =
          quality.consumedIndices.contains(prevIndex) ||
          lang.consumedIndices.contains(prevIndex) ||
          NoiseRemover.isNoise(tokens[prevIndex]);
      if (_stem(filename).contains('-') &&
          precededByMetadata &&
          !quality.consumedIndices.contains(lastIndex) &&
          !episode.consumedIndices.contains(lastIndex) &&
          !lang.consumedIndices.contains(lastIndex) &&
          RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{1,23}$').hasMatch(last)) {
        groupIndices.add(lastIndex);
        releaseGroup = last;
      }
    }

    // ── 6. Indices à exclure pour l'extraction du titre ───────────────────
    final excluded = <int>{
      ...groupIndices,
      ...quality.consumedIndices,
      ...lang.consumedIndices,
      ...episode.consumedIndices,
    };

    // ── 7. Tokens restants → candidats titre ──────────────────────────────
    // When an episode marker is present, everything after it is the episode
    // title, not the series title. Keeping those tokens gave every episode of
    // a show its own title ("Show Episode Name") and therefore its own
    // canonical key: the Smart Library split the season into one work per
    // episode and looked each one up separately. Only the tokens before the
    // first marker identify the work.
    final markerStart = episode.consumedIndices.isEmpty
        ? null
        : episode.consumedIndices.reduce((a, b) => a < b ? a : b);

    List<String> collectTitleTokens({required bool beforeMarker}) {
      final result = <String>[];
      for (var i = 0; i < tokens.length; i++) {
        if (excluded.contains(i)) continue;
        if (markerStart != null &&
            (beforeMarker ? i >= markerStart : i < markerStart)) {
          continue;
        }
        final t = tokens[i];
        if (NoiseRemover.isNoise(t)) continue;
        // Ignorer les tokens purement numériques résiduels
        if (RegExp(r'^\d+$').hasMatch(t)) continue;
        result.add(t);
      }
      return result;
    }

    var titleTokens = collectTitleTokens(beforeMarker: true);
    // "S01E01 - The Title" puts the work name after the marker; fall back to
    // those tokens only when nothing usable precedes it.
    var titleFromMarker = false;
    if (titleTokens.isEmpty && markerStart != null) {
      titleTokens = collectTitleTokens(beforeMarker: false);
      titleFromMarker = titleTokens.isNotEmpty;
    }

    // ── 8. Reconstitution du titre ────────────────────────────────────────
    final rawTitle = titleTokens.join(' ');
    String? yearFallback;
    if (titleTokens.isEmpty) {
      for (final token in tokens) {
        final value = int.tryParse(token);
        if (value != null && value >= 1900 && value <= 2099) {
          yearFallback = token;
          break;
        }
      }
    }
    var title = _cleanTitle(rawTitle);

    // ── 9. Type de média + métadonnées de chemin ─────────────────────────
    final kind = _detectKind(
      filename,
      episode,
      releaseGroup: releaseGroup,
      language: lang.language,
    );
    var chapter = episode.chapter;
    var volume = episode.volume;
    String? artist;
    String? album;
    if (kind == LocalMediaKind.manga) {
      // Le volume/chapitre peut vivre dans un dossier parent
      // ("/Manga/Berserk/Vol. 2/page.cbz") : la tokenisation ne voit que le
      // basename, il faut donc relire le chemin.
      final pathMeta = _mangaPathMetadata(filename);
      volume ??= pathMeta.volume;
      chapter ??= pathMeta.chapter;
      // Un fichier de page ("page.cbz") n'est pas un titre : on préfère le
      // dossier manga ("Berserk").
      final parentTitle = _mangaParentTitle(filename);
      if (parentTitle != null && _isPageLikeTitle(title)) {
        title = parentTitle;
      }
    } else if (kind == LocalMediaKind.music) {
      // "Artist - Title" is the dominant convention for a tagged-less file.
      // The parent folder supplies the album, its parent the artist, mirroring
      // the usual "Artist/Album/NN Title.mp3" layout.
      final musicMeta = _musicMetadata(filename, title);
      title = tagTitle?.trim().isNotEmpty == true
          ? tagTitle!.trim()
          : musicMeta.title;
      artist = tagArtist?.trim().isNotEmpty == true
          ? tagArtist!.trim()
          : musicMeta.artist;
      album = tagAlbum?.trim().isNotEmpty == true
          ? tagAlbum!.trim()
          : musicMeta.album;
    } else if (kind == LocalMediaKind.series || kind == LocalMediaKind.anime) {
      // "Breaking Bad/Season 1/S01E01 - Pilot.mkv" carries no work name in
      // the filename: the episode title must not become the work title, or
      // the season splits into one work per episode. The show folder is the
      // only reliable source, so use it when the parse had to fall back to
      // the post-marker tokens (or found nothing at all).
      if (titleFromMarker || title.isEmpty) {
        final parentTitle = _seriesParentTitle(filename);
        if (parentTitle != null) title = parentTitle;
      }
    }

    // ── 10. Clé canonique ────────────────────────────────────────────────
    final canonical = CanonicalKey.generate(title.isEmpty ? filename : title);

    // ── 11. Score de confiance ────────────────────────────────────────────
    final conf = _computeConfidence(
      hasTitle: title.isNotEmpty,
      hasEpisode: !episode.isEmpty,
      hasQuality: quality.resolution != null,
      hasLang: lang.language != null,
      tokenCount: tokens.length,
    );

    return NormalizeResult(
      title: title.isEmpty
          ? (yearFallback ?? _fallbackTitle(filename))
          : title,
      canonicalKey: canonical,
      kind: kind,
      season: episode.season,
      episode: episode.episode,
      chapter: chapter,
      volume: volume,
      part: episode.part,
      quality: quality.resolution,
      codec: quality.videoCodec,
      audioCodec: quality.audioCodec,
      language: lang.language,
      releaseGroup: releaseGroup,
      confidence: conf,
      artist: artist,
      album: album,
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  static String _cleanTitle(String raw) {
    return raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        // Capitaliser la première lettre
        .replaceFirstMapped(RegExp(r'^[a-z]'), (m) => m.group(0)!.toUpperCase());
  }

  /// Dernier segment du chemin (nom de fichier), utilisé pour savoir si un
  /// groupe de release a pu être collé par un tiret (`x265-GROUP`).
  static String _stem(String filename) {
    final parts = filename.split(RegExp(r'[/\\]'));
    return parts.isEmpty ? filename : parts.last;
  }

  static String _fallbackTitle(String filename) {
    var name = filename;
    final slash = filename.lastIndexOf(RegExp(r'[/\\]'));
    if (slash >= 0) name = filename.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    return name.replaceAll(RegExp(r'[_\-\.]'), ' ').trim();
  }

  static String _stemWithoutExtension(String filename) {
    final base = _stem(filename);
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }

  static bool _isOpaqueClip(String filename) =>
      _opaqueClipName.hasMatch(_stemWithoutExtension(filename));

  static String _screenRecordingTitle(String filename) {
    final stem = _stemWithoutExtension(filename);
    final date = RegExp(
      r'(20\d{2})(\d{2})(\d{2})[ _-]?(\d{2})(\d{2})\d{2}',
    ).firstMatch(stem);
    if (date != null) {
      return 'Screen Recording ${date.group(1)}-${date.group(2)}-'
          '${date.group(3)} ${date.group(4)}:${date.group(5)}';
    }
    final cleaned = _cleanTitle(_fallbackTitle(filename));
    return cleaned.toLowerCase().startsWith('screen recording')
        ? cleaned
        : 'Screen Recording $cleaned';
  }

  static String _opaqueClipTitle(String filename) {
    final stem = _stemWithoutExtension(filename);
    final epoch = RegExp(r'[_\-](\d{10,13})$').firstMatch(stem);
    final raw = int.tryParse(epoch?.group(1) ?? '');
    if (raw != null) {
      final date = DateTime.fromMillisecondsSinceEpoch(
        raw < 100000000000 ? raw * 1000 : raw,
      );
      String two(int value) => value.toString().padLeft(2, '0');
      return 'Clip ${date.year}-${two(date.month)}-${two(date.day)} '
          '${two(date.hour)}:${two(date.minute)}';
    }
    return 'Clip ${stem.substring(0, stem.length < 6 ? stem.length : 6)}';
  }

  /// Extracts a music track's title, artist and album from its path.
  ///
  /// Filenames follow "Artist - Title" (or "NN - Artist - Title"); the parent
  /// folder is the album and its parent the artist, matching the common
  /// "Artist/Album/NN Title.mp3" layout. Any part that is missing stays null.
  static ({String title, String? artist, String? album}) _musicMetadata(
    String filename,
    String fallbackTitle,
  ) {
    final parts = filename
        .split(RegExp(r'[/\\]'))
        .where((part) => part.isNotEmpty)
        .toList();
    final base = parts.isEmpty ? filename : parts.last;
    final stem = base.replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '');
    final dirs = parts.length > 1 ? parts.sublist(0, parts.length - 1) : <String>[];

    // Split on the LAST " - " so "Artist - Sub - Title" keeps a single artist.
    var title = stem.trim();
    String? artist;
    final dash = stem.lastIndexOf(' - ');
    if (dash > 0) {
      artist = stem.substring(0, dash).trim();
      title = stem.substring(dash + 3).trim();
      // Drop a leading track number ("01 - " or "01. ") from the artist side.
      artist = artist.replaceFirst(RegExp(r'^\d{1,3}[.)]?\s*'), '').trim();
    } else {
      // Strip a leading track number from a plain "01 Title" filename.
      title = title.replaceFirst(RegExp(r'^\d{1,3}[.)]?\s+'), '').trim();
    }
    if (title.isEmpty) title = fallbackTitle;
    if (artist != null && artist.isEmpty) artist = null;

    // "Artist/Album/NN Title" — use the folders only when the name was silent.
    String? album;
    final cleanedDirs = dirs.where((d) => !_isGenericMusicFolder(d)).toList();
    if (cleanedDirs.isNotEmpty) {
      album = _cleanTitle(cleanedDirs.last);
      if (artist == null && cleanedDirs.length >= 2) {
        artist = _cleanTitle(cleanedDirs[cleanedDirs.length - 2]);
      }
    }
    return (title: title, artist: artist, album: album);
  }

  static bool _isGenericMusicFolder(String name) {
    return const {
      'music',
      'musique',
      'audio',
      'songs',
      'song',
      'tracks',
      'track',
      'albums',
      'download',
      'downloads',
      'storage',
      'emulated',
      '0',
      'sdcard',
    }.contains(name.toLowerCase().trim());
  }

  /// Extrait le volume/chapitre depuis les dossiers parents
  /// ("/Manga/Berserk/Vol. 2/page.cbz" → volume 2).
  static ({int? volume, int? chapter}) _mangaPathMetadata(String filename) {
    final parts = filename.split(RegExp(r'[/\\]'));
    int? volume, chapter;
    for (var i = 0; i < parts.length - 1; i++) {
      final seg = parts[i];
      final vol = RegExp(
        r'^(?:volume|vol)[ ._-]{1,2}(\d{1,4})$',
        caseSensitive: false,
      ).firstMatch(seg);
      if (vol != null) {
        volume ??= int.parse(vol.group(1)!);
        continue;
      }
      final chap = RegExp(
        r'^(?:chapter|chap|ch)[ ._-]{1,2}(\d{1,5})$',
        caseSensitive: false,
      ).firstMatch(seg);
      if (chap != null) chapter ??= int.parse(chap.group(1)!);
    }
    return (volume: volume, chapter: chapter);
  }

  /// Vrai si le "titre" n'est en réalité qu'un nom de page générique
  /// ("page", "001", "cover"…), auquel cas le dossier manga est plus fiable.
  static bool _isPageLikeTitle(String title) {
    final normalized = title.toLowerCase().trim();
    if (normalized.isEmpty) return true;
    if (RegExp(r'^\d+$').hasMatch(normalized)) return true;
    return const {
      'page',
      'pages',
      'scan',
      'scan1',
      'cover',
      'front',
      'back',
      'img',
      'image',
      'photo',
      'untitled',
    }.contains(normalized);
  }

  static String? _mangaParentTitle(String filename) {
    final parts = filename
        .split(RegExp(r'[/\\]'))
        .where((part) => part.isNotEmpty)
        .toList();
    const mangaFolders = {
      'manga',
      'manhwa',
      'manhua',
      'comic',
      'comics',
      'scan',
      'scans',
    };
    for (var i = 0; i < parts.length - 1; i++) {
      if (mangaFolders.contains(parts[i].toLowerCase()) &&
          i + 1 < parts.length - 1) {
        return _cleanTitle(parts[i + 1]);
      }
    }
    return null;
  }

  /// The show folder for an episode file whose own name carries no work title.
  ///
  /// Walks up from the file until a folder that is not a generic container
  /// ("Shows", "Downloads", "Season 2", "Disc 1", …) is found. The year in
  /// "Breaking Bad (2008)" is dropped so the key matches the filenames that
  /// carry the show name.
  static String? _seriesParentTitle(String filename) {
    final parts = filename
        .split(RegExp(r'[/\\]'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length < 2) return null;
    const generic = {
      'shows',
      'show',
      'series',
      'serie',
      'séries',
      'tv',
      'television',
      'anime',
      'animes',
      'anime series',
      'downloads',
      'download',
      'videos',
      'video',
      'movies',
      'movie',
      'films',
      'film',
      'media',
      'sdcard',
      'storage',
      'emulated',
      'specials',
      'extras',
      'featurettes',
      'bonus',
      'samples',
      '0',
    };
    final season = RegExp(
      r'^(?:season|saison|staffel|temporada)[ ._-]*\d{1,3}\b',
      caseSensitive: false,
    );
    final shortSeason = RegExp(r'^s\d{1,3}$', caseSensitive: false);
    final disc = RegExp(
      r'^(?:disc|disk|cd|dvd)[ ._-]*\d{1,3}\b',
      caseSensitive: false,
    );
    final year = RegExp(r'^(?:19|20)\d{2}$');
    for (var i = parts.length - 2; i >= 0; i--) {
      final raw = parts[i].trim();
      if (raw.isEmpty) continue;
      final lower = raw.toLowerCase();
      if (generic.contains(lower) ||
          season.hasMatch(lower) ||
          shortSeason.hasMatch(lower) ||
          disc.hasMatch(lower) ||
          year.hasMatch(lower)) {
        continue;
      }
      final cleaned = _cleanTitle(
        raw
            .replaceAll(RegExp(r'[._]+'), ' ')
            .replaceAll(RegExp(r'[\[\(]\s*(?:19|20)\d{2}\s*[\]\)]'), ' '),
      );
      return cleaned.isEmpty ? null : cleaned;
    }
    return null;
  }

  static LocalMediaKind _detectKind(
    String filename,
    EpisodeResult ep, {
    String? releaseGroup,
    String? language,
  }) {
    final ext = _extension(filename).toLowerCase();
    // Formats exclusivement manga/comics
    if (const {'.cbz', '.cbr', '.cbt', '.cb7'}.contains(ext)) {
      return LocalMediaKind.manga;
    }

    // Audio → music. Checked before the video block so a music library never
    // leaks into the Watch surface.
    if (const {
      '.mp3', '.m4a', '.aac', '.flac', '.opus', '.ogg', '.oga', '.wav', '.wma',
      '.alac', '.aiff', '.aif', '.ape', '.wv', '.mka',
    }.contains(ext)) {
      return LocalMediaKind.music;
    }

    // A plain ZIP is treated as manga only when its path or name gives a
    // comic/chapter signal. This avoids indexing arbitrary ZIP downloads as
    // manga while still supporting common manga archives.
    if (ext == '.zip' &&
        (RegExp(
              r'(^|[/\\._ -])(manga|comic|comics|scanlation)([/\\._ -]|$)',
            ).hasMatch(filename.toLowerCase()) ||
            RegExp(
              r'\b(ch(?:apter)?|vol(?:ume)?)\.?\s*\d+',
              caseSensitive: false,
            ).hasMatch(filename))) {
      return LocalMediaKind.manga;
    }
    // Novels
    if (const {'.epub', '.mobi', '.azw3'}.contains(ext)) {
      return LocalMediaKind.novel;
    }
    // Vidéo → anime, série ou film. An episode is a series by default;
    // "anime" requires an explicit path/release-group/JP-audio signal so
    // ordinary TV episodes are not misclassified.
    if (videoExtensions.contains(ext)) {
      final anime = ContentClassifier.isAnime(
        filename,
        releaseGroup: releaseGroup,
        language: language,
        hasEpisode: ep.episode != null || ep.season != null,
      );
      if (ep.episode != null || ep.season != null) {
        if (anime) return LocalMediaKind.anime;
        // A bare number in a /Movies folder ("Dune 2.mkv") is a sequel, not
        // an episode. Explicit SxxE/E05 markers still win.
        if (!ep.explicit && ContentClassifier.isMoviePath(filename)) {
          return LocalMediaKind.movie;
        }
        return LocalMediaKind.series;
      }
      return anime ? LocalMediaKind.anime : LocalMediaKind.movie;
    }
    // Images → manga probable
    if (const {'.jpg', '.jpeg', '.png', '.webp', '.avif'}.contains(ext)) {
      return LocalMediaKind.manga;
    }
    return LocalMediaKind.unknown;
  }

  static String _extension(String path) {
    final i = path.lastIndexOf('.');
    return i >= 0 ? path.substring(i) : '';
  }

  static double _computeConfidence({
    required bool hasTitle,
    required bool hasEpisode,
    required bool hasQuality,
    required bool hasLang,
    required int tokenCount,
  }) {
    double score = 0.0;
    if (hasTitle) score += 0.45;
    if (hasEpisode) score += 0.30;
    if (hasQuality) score += 0.15;
    if (hasLang) score += 0.10;
    // Pénalité si très peu de tokens (filename trop court/bruité)
    if (tokenCount < 2) score *= 0.5;
    return score.clamp(0.0, 1.0);
  }
}
