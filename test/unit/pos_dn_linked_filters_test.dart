import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_linked_filters.dart';

void main() {
  PosDnGroupTree tree(Map<String, String?> parentOf) => PosDnGroupTree.fromRows([
        for (final e in parentOf.entries) {'name': e.key, 'parent': e.value},
      ], 'parent')!;

  final groups = tree(const {
    'All': null,
    'Retail': 'All',
    'Boutique': 'Retail',
    'Outlet': 'Boutique',
    'Wholesale': 'All',
  });

  group('PosDnGroupTree', () {
    test('no rows is no tree', () {
      expect(PosDnGroupTree.fromRows(const [], 'parent'), isNull);
      expect(
          PosDnGroupTree.fromRows(const [
            {'name': ''},
            {'parent': 'All'},
          ], 'parent'),
          isNull);
    });

    test('a group stands for itself and every group under it', () {
      expect(groups.withDescendants(['Retail']),
          {'Retail', 'Boutique', 'Outlet'});
      expect(groups.withDescendants(['Outlet', 'Wholesale']),
          {'Outlet', 'Wholesale'});
      expect(groups.withDescendants(['All']),
          {'All', 'Retail', 'Boutique', 'Outlet', 'Wholesale'});
      expect(groups.withDescendants(const []), isEmpty);
      // A name the tree does not know is kept as chosen.
      expect(groups.withDescendants(['Gone']), {'Gone'});
    });

    test('ancestors are the groups above', () {
      expect(groups.withAncestors(['Outlet']),
          {'Outlet', 'Boutique', 'Retail', 'All'});
      expect(groups.withAncestors(['All']), {'All'});
      expect(groups.withAncestors(['Gone']), {'Gone'});
    });

    test('a loop or a self-parent in the data ends', () {
      final loop = tree(const {'A': 'B', 'B': 'A', 'C': 'C', 'D': 'A'});
      expect(loop.withAncestors(['D']), {'D', 'A', 'B'});
      expect(loop.withDescendants(['A']), {'A', 'B', 'D'});
      expect(loop.withDescendants(['C']), {'C'});
    });
  });

  group('PosDnLinkedFilter', () {
    const of = {
      'ACME': {'Retail'},
      'BOLT': {'Wholesale'},
      'CADE': {'Outlet'},
      'MIX': {'Wholesale', 'Boutique'},
    };

    test('matched groups: with sub-groups, or as chosen without the tree', () {
      expect(PosDnLinkedFilter.matched(['Boutique'], groups),
          {'Boutique', 'Outlet'});
      expect(PosDnLinkedFilter.matched(['Boutique'], null), {'Boutique'});
    });

    test('groups holding the members: own groups and the groups above', () {
      expect(
          PosDnLinkedFilter.groupsHolding(const {
            'CADE': {'Outlet'},
          }, groups),
          ['All', 'Boutique', 'Outlet', 'Retail']);
      expect(
          PosDnLinkedFilter.groupsHolding(const {
            'CADE': {'Outlet'},
            'BOLT': {'Wholesale'},
          }, null),
          ['Outlet', 'Wholesale']);
      expect(PosDnLinkedFilter.groupsHolding(const {}, groups), isEmpty);
    });

    test('stale members sit only in groups outside the chosen ones', () {
      List<String> stale(List<String> chosen, {PosDnGroupTree? t}) =>
          PosDnLinkedFilter.stale(
            members: const ['ACME', 'BOLT', 'CADE', 'MIX', 'NEW'],
            groups: chosen,
            groupsOfMembers: of,
            tree: t,
          );

      // NEW is unknown and always kept.
      expect(stale(['Retail'], t: groups), ['BOLT']);
      expect(stale(['Wholesale'], t: groups), ['ACME', 'CADE']);
      expect(stale(['All'], t: groups), isEmpty);
      expect(stale(['Retail', 'Wholesale'], t: groups), isEmpty);
      // Without the tree a sub-group cannot be told from an outside group.
      expect(stale(['Retail']), isEmpty);
      // A group the tree does not hold may be under a chosen one.
      expect(
          PosDnLinkedFilter.stale(
            members: const ['ODD'],
            groups: const ['Retail'],
            groupsOfMembers: const {
              'ODD': {'Brand New'},
            },
            tree: groups,
          ),
          isEmpty);
      // No group chosen: nothing can be stale.
      expect(stale(const [], t: groups), isEmpty);
    });

    test('nothing is stale when the groups of the members are not known', () {
      expect(
          PosDnLinkedFilter.stale(
            members: const ['ACME'],
            groups: const ['Wholesale'],
            groupsOfMembers: const {},
            tree: groups,
          ),
          isEmpty);
    });
  });
}
