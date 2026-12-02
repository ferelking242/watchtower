import 'package:isar_community/isar.dart';

/// Placeholder type for the pre-music `LocalIndexedItem` collection.
///
/// Isar stores a collection's property offsets in the database. Opening a
/// database whose `LocalIndexedItem` rows were written before `artist`,
/// `album`, `durationSeconds` and `userLocked` existed with the current schema
/// makes the native side read those older records with the new offsets. That
/// panics inside `libisar` (SIGABRT) before Dart can catch it. This schema
/// matches the old layout so the collection can be opened and cleared; the
/// local indexer rebuilds it afterwards.
class LegacyLocalIndexedItem {
  int id = Isar.autoIncrement;
}

const legacyLocalIndexedItemSchema = CollectionSchema<LegacyLocalIndexedItem>(
  name: r'LocalIndexedItem',
  id: 6736314745990097625,
  properties: {
    r'audioCodec': PropertySchema(
      id: 0,
      name: r'audioCodec',
      type: IsarType.string,
    ),
    r'canonicalKey': PropertySchema(
      id: 1,
      name: r'canonicalKey',
      type: IsarType.string,
    ),
    r'chapter': PropertySchema(id: 2, name: r'chapter', type: IsarType.long),
    r'codec': PropertySchema(id: 3, name: r'codec', type: IsarType.string),
    r'confidence': PropertySchema(
      id: 4,
      name: r'confidence',
      type: IsarType.double,
    ),
    r'duplicateIds': PropertySchema(
      id: 5,
      name: r'duplicateIds',
      type: IsarType.longList,
    ),
    r'episode': PropertySchema(id: 6, name: r'episode', type: IsarType.long),
    r'filePath': PropertySchema(
      id: 7,
      name: r'filePath',
      type: IsarType.string,
    ),
    r'fileSize': PropertySchema(id: 8, name: r'fileSize', type: IsarType.long),
    r'indexedAt': PropertySchema(
      id: 9,
      name: r'indexedAt',
      type: IsarType.long,
    ),
    r'kind': PropertySchema(
      id: 10,
      name: r'kind',
      type: IsarType.byte,
      enumMap: _legacyKindEnumValueMap,
    ),
    r'language': PropertySchema(
      id: 11,
      name: r'language',
      type: IsarType.string,
    ),
    r'mimeType': PropertySchema(
      id: 12,
      name: r'mimeType',
      type: IsarType.string,
    ),
    r'modifiedAt': PropertySchema(
      id: 13,
      name: r'modifiedAt',
      type: IsarType.long,
    ),
    r'part': PropertySchema(id: 14, name: r'part', type: IsarType.long),
    r'quality': PropertySchema(id: 15, name: r'quality', type: IsarType.string),
    r'rawFilename': PropertySchema(
      id: 16,
      name: r'rawFilename',
      type: IsarType.string,
    ),
    r'releaseGroup': PropertySchema(
      id: 17,
      name: r'releaseGroup',
      type: IsarType.string,
    ),
    r'season': PropertySchema(id: 18, name: r'season', type: IsarType.long),
    r'title': PropertySchema(id: 19, name: r'title', type: IsarType.string),
    r'updatedAt': PropertySchema(
      id: 20,
      name: r'updatedAt',
      type: IsarType.long,
    ),
    r'volume': PropertySchema(id: 21, name: r'volume', type: IsarType.long),
  },
  estimateSize: _legacyEstimateSize,
  serialize: _legacySerialize,
  deserialize: _legacyDeserialize,
  deserializeProp: _legacyDeserializeProp,
  idName: r'id',
  indexes: {
    r'canonicalKey': IndexSchema(
      id: 2718281828459045235,
      name: r'canonicalKey',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'canonicalKey',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    r'filePath': IndexSchema(
      id: 1618033988749894848,
      name: r'filePath',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'filePath',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    r'title': IndexSchema(
      id: 1234567890123456789,
      name: r'title',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'title',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},
  getId: _legacyGetId,
  getLinks: _legacyGetLinks,
  attach: _legacyAttach,
  version: Isar.version,
);

const _legacyKindEnumValueMap = {
  'anime': 0,
  'series': 1,
  'movie': 2,
  'manga': 3,
  'novel': 4,
  'unknown': 5,
};

int _legacyEstimateSize(
  LegacyLocalIndexedItem object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) => 0;

void _legacySerialize(
  LegacyLocalIndexedItem object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {}

LegacyLocalIndexedItem _legacyDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) => LegacyLocalIndexedItem();

dynamic _legacyDeserializeProp(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) => null;

Id _legacyGetId(LegacyLocalIndexedItem object) => object.id;

List<IsarLinkBase<dynamic>> _legacyGetLinks(LegacyLocalIndexedItem object) =>
    const [];

void _legacyAttach(
  IsarCollection<LegacyLocalIndexedItem> collection,
  int id,
  LegacyLocalIndexedItem object,
) {}
