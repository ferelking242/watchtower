import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'dart:typed_data';

import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/page.dart';
import 'package:watchtower/services/get_chapter_pages.dart';

class UChapDataPreload {
  Chapter? chapter;
  Directory? directory;
  PageUrl? pageUrl;
  bool? isLocale;
  Uint8List? archiveImage;
  int? index;
  GetChapterPagesModel? chapterUrlModel;
  int? pageIndex;
  Uint8List? cropImage;
  bool isTransitionPage;
  Chapter? nextChapter;
  String? mangaName;
  bool? isLastChapter;

  /// Cached rendered dimensions (set after image first loads)
  double? loadedHeight;
  double? loadedWidth;

  /// Intrinsic pixel size of the decoded bitmap. Unlike [loadedWidth], this
  /// is not replaced by the viewport width, so TV cinema can pick one shared
  /// width without upscaling every strip to the screen.
  double? intrinsicWidth;
  double? intrinsicHeight;

  UChapDataPreload(
    this.chapter,
    this.directory,
    this.pageUrl,
    this.isLocale,
    this.archiveImage,
    this.index,
    this.chapterUrlModel,
    this.pageIndex, {
    this.cropImage,
    this.isTransitionPage = false,
    this.nextChapter,
    this.mangaName,
    this.isLastChapter = false,
  });

  UChapDataPreload.transition({
    required Chapter currentChapter,
    required this.nextChapter,
    required String this.mangaName,
    required int this.pageIndex,
    this.isLastChapter = false,
  }) : chapter = currentChapter,
       isTransitionPage = true,
       directory = null,
       pageUrl = null,
       isLocale = null,
       archiveImage = null,
       index = null,
       chapterUrlModel = null,
       cropImage = null;
}
