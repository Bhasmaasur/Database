import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/collections/models/user.dart';
import 'package:database/utils/folder_tree.dart';

Collection folder(
  int id,
  String name, {
  int? into,
  CollectionType type = CollectionType.folder,
  bool isDeleted = false,
}) => Collection(
  id,
  User(id: 1, email: 'me@example.com'),
  '',
  null,
  name,
  null,
  null,
  type,
  CollectionAttributes(),
  const [],
  const [],
  0,
  isDeleted: isDeleted,
)..mMdPubEncodedJson = jsonEncode({'parent': into});

void main() {
  test('deep trees keep order without recursive traversal', () {
    final levels = List.generate(
      4000,
      (i) => folder(i + 1, 'Level $i', into: i > 0 ? i : null),
    );
    final tree = FolderTree(levels.reversed);
    final flat = tree.list();
    expect(flat.length, levels.length);
    expect(flat.last.$2, 3999);
    expect(tree.descendantsOf(levels.first), levels.skip(1));
  });
  List<String?> names(Iterable<Collection> folders) => [
    for (final folder in folders) folder.name,
  ];

  final important = folder(1, 'Important', type: CollectionType.favorites);
  final loose = folder(2, 'Loose', type: CollectionType.uncategorized);
  final work = folder(10, 'Work');
  final bills = folder(11, 'Bills');
  final year = folder(12, '2026', into: 11);
  final power = folder(13, 'Power', into: 12);
  final water = folder(14, 'Water', into: 12);
  final tree = FolderTree([water, loose, work, power, important, year, bills]);

  test('knows what is in what', () {
    expect(names(tree.childrenOf(null)), [
      'Important',
      'Bills',
      'Work',
      'Loose',
    ]);
    expect(names(tree.childrenOf(year)), ['Power', 'Water']);
    expect(tree.childrenOf(work), isEmpty);
    expect(tree.parentOf(power), year);
    expect(names(tree.ancestorsOf(power)), ['Bills', '2026']);
    expect(names(tree.descendantsOf(bills)), ['2026', 'Power', 'Water']);
    expect(tree.placeOf(power), 'Bills / 2026');
    expect(tree.placeOf(bills), isNull);
    expect(
      [for (final (folder, depth) in tree.list()) '$depth ${folder.name}'],
      [
        '0 Important',
        '0 Bills',
        '1 2026',
        '2 Power',
        '2 Water',
        '0 Work',
        '0 Loose',
      ],
    );
  });

  test('nothing goes into itself, or where folders cannot be', () {
    expect(tree.canMove(bills, work), isTrue);
    expect(tree.canMove(power, null), isTrue);
    expect(tree.canMove(power, bills), isTrue);
    expect(tree.canMove(bills, bills), isFalse);
    expect(tree.canMove(bills, power), isFalse);
    expect(tree.canMove(work, important), isFalse);
    expect(tree.canMove(work, loose), isFalse);
    expect(tree.canMove(important, work), isFalse);
  });

  test('folders of a deleted one are at the top', () {
    final tree = FolderTree([
      folder(20, 'Gone', isDeleted: true),
      folder(21, 'Left over', into: 20),
      folder(22, 'Unknown parent', into: 99),
      folder(23, 'In important', into: 1),
      important,
    ]);
    expect(names(tree.childrenOf(null)), [
      'Important',
      'In important',
      'Left over',
      'Unknown parent',
    ]);
  });

  test('folders that two phones put into each other are not lost', () {
    // Whatever order they come in, every phone shows the same.
    final folders = [
      folder(30, 'A', into: 32),
      folder(31, 'B', into: 30),
      folder(32, 'C', into: 31),
      folder(33, 'D', into: 31),
      folder(34, 'Itself', into: 34),
    ];
    for (final order in [folders, folders.reversed]) {
      final tree = FolderTree(order);
      expect(
        [for (final (folder, depth) in tree.list()) '$depth ${folder.name}'],
        ['0 A', '1 B', '2 C', '2 D', '0 Itself'],
      );
    }
  });
}
