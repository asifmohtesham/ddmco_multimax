import 'package:multimax/app/data/providers/api_provider.dart';

/// A tree DocType (Customer Group, Item Group) as group → parent group.
///
/// The report matches a chosen group together with every group under it, so
/// the filter sheet needs the tree to offer and to check the same set.
class PosDnGroupTree {
  /// Every group; a root has no entry in [_parentOf].
  final Set<String> _names;
  final Map<String, String> _parentOf;

  const PosDnGroupTree._(this._names, this._parentOf);

  /// Built from `name` and [parentField] rows; null when there are no rows,
  /// which is how a failed read looks.
  static PosDnGroupTree? fromRows(
      Iterable<Map<String, dynamic>> rows, String parentField) {
    final names = <String>{};
    final parentOf = <String, String>{};
    for (final row in rows) {
      final name = (row['name'] ?? '').toString();
      if (name.isEmpty) continue;
      names.add(name);
      final parent = (row[parentField] ?? '').toString();
      if (parent.isNotEmpty && parent != name) parentOf[name] = parent;
    }
    return names.isEmpty ? null : PosDnGroupTree._(names, parentOf);
  }

  bool contains(String group) => _names.contains(group);

  /// [group]'s parents, nearest first. Stops at a loop in bad data.
  Iterable<String> _ancestors(String group) sync* {
    final seen = <String>{group};
    var parent = _parentOf[group];
    while (parent != null && seen.add(parent)) {
      yield parent;
      parent = _parentOf[parent];
    }
  }

  /// [groups] and every group under them.
  Set<String> withDescendants(Iterable<String> groups) {
    final chosen = groups.toSet();
    return {
      ...chosen,
      for (final name in _names)
        if (_ancestors(name).any(chosen.contains)) name,
    };
  }

  /// [groups] and every group above them.
  Set<String> withAncestors(Iterable<String> groups) => {
        for (final group in groups) ...[group, ..._ancestors(group)],
      };
}

/// Two report filters that depend on each other: a tree of groups and the
/// records that sit in those groups ("members").
class PosDnLinkedFilter {
  final String groupDoctype;

  /// The group's link to its parent group.
  final String parentField;

  /// Where a member's groups are read from, and the fields naming the member
  /// and its group in those rows.
  final String memberDoctype;
  final String memberField;
  final String groupField;

  /// Several rows can name the same member: one row for each pair is enough.
  final bool distinctPairs;

  const PosDnLinkedFilter({
    required this.groupDoctype,
    required this.parentField,
    required this.memberDoctype,
    required this.memberField,
    required this.groupField,
    this.distinctPairs = false,
  });

  /// Customer Group ↔ Customer.
  static const customers = PosDnLinkedFilter(
    groupDoctype: 'Customer Group',
    parentField: 'parent_customer_group',
    memberDoctype: 'Customer',
    memberField: 'name',
    groupField: 'customer_group',
  );

  /// Item Group ↔ Variant Of. The report filters on the item group of the
  /// **variant** on the row, so a template's groups are those of its variants:
  /// a few templates have variants in a group other than their own.
  static const templates = PosDnLinkedFilter(
    groupDoctype: 'Item Group',
    parentField: 'parent_item_group',
    memberDoctype: 'Item',
    memberField: 'variant_of',
    groupField: 'item_group',
    distinctPairs: true,
  );

  /// The whole group tree, or null when it cannot be read.
  Future<PosDnGroupTree?> loadTree(ApiProvider api) async {
    final rows = await api.getList(
      null,
      doctype: groupDoctype,
      fields: ['name', parentField],
      limit: 0, // every row: the tree is useless in part
      orderBy: 'name asc',
    );
    return PosDnGroupTree.fromRows(rows, parentField);
  }

  /// Each of [members] → the groups it sits in. A member the server says
  /// nothing about is left out, and an empty map means the read failed:
  /// callers treat both as "not known", never as "in no group".
  Future<Map<String, Set<String>>> groupsOf(
      ApiProvider api, List<String> members) async {
    if (members.isEmpty) return const {};
    final rows = await api.getList(
      null,
      doctype: memberDoctype,
      fields: [memberField, groupField],
      filters: {
        memberField: ['in', members],
      },
      groupBy: distinctPairs ? '$memberField, $groupField' : '',
      limit: 0,
      orderBy: '$memberField asc',
    );
    final out = <String, Set<String>>{};
    for (final row in rows) {
      final member = (row[memberField] ?? '').toString();
      final group = (row[groupField] ?? '').toString();
      if (member.isEmpty || group.isEmpty) continue;
      (out[member] ??= <String>{}).add(group);
    }
    return out;
  }

  /// The groups the report will match for [groups]: with their sub-groups
  /// when the tree is known, as chosen otherwise.
  static Set<String> matched(Iterable<String> groups, PosDnGroupTree? tree) =>
      tree?.withDescendants(groups) ?? groups.toSet();

  /// The groups worth offering for members in [groupsOfMembers]: their own
  /// groups and, when the tree is known, the groups above them (choosing a
  /// parent group matches the member too). Sorted.
  static List<String> groupsHolding(
      Map<String, Set<String>> groupsOfMembers, PosDnGroupTree? tree) {
    final own = {for (final groups in groupsOfMembers.values) ...groups};
    return (tree?.withAncestors(own) ?? own).toList()..sort();
  }

  /// The [members] that can return no row once [groups] are chosen: every
  /// group they sit in is outside the chosen groups and their sub-groups.
  /// A member with no entry in [groupsOfMembers] is kept, and so is every
  /// member when [tree] is not known: the report matches sub-groups, so
  /// without the tree nobody can be said to be outside.
  static List<String> stale({
    required List<String> members,
    required List<String> groups,
    required Map<String, Set<String>> groupsOfMembers,
    required PosDnGroupTree? tree,
  }) {
    if (tree == null || groups.isEmpty || groupsOfMembers.isEmpty) {
      return const [];
    }
    final within = matched(groups, tree);
    return [
      for (final member in members)
        // A group the tree does not hold (new, or not readable by this user)
        // may be under a chosen one: such a member is kept.
        if (groupsOfMembers[member] case final own?
            when own.every((g) => tree.contains(g) && !within.contains(g)))
          member,
    ];
  }
}
