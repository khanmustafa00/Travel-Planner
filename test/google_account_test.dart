import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/account_resolver.dart';

void main() {
  group('decideAccount — name fallback', () {
    test('new Google user: name comes from full_name and is written back', () {
      final d = decideAccount(
        metadata: {'full_name': 'Ayesha Baig', 'avatar_url': 'x'},
        profile: {'name': null, 'is_provider': false, 'is_admin': false},
        email: 'ayesha@gmail.com',
        isNewAccount: true,
      );
      expect(d.name, 'Ayesha Baig');
      expect(d.metadataUpdates['name'], 'Ayesha Baig');
    });

    test('empty profile name falls back to metadata name, then email', () {
      expect(
        decideAccount(metadata: {'name': 'Ali'}, profile: {'name': '  '}).name,
        'Ali',
      );
      expect(
        decideAccount(metadata: const {}, email: 'karim@x.pk').name,
        'karim',
      );
      expect(decideAccount().name, 'Traveler');
    });

    test('existing profile name wins and metadata name is not replaced', () {
      final d = decideAccount(
        metadata: {'name': 'Old Name', 'full_name': 'Google Name'},
        profile: {'name': 'Profile Name'},
      );
      expect(d.name, 'Profile Name');
      expect(d.metadataUpdates.containsKey('name'), isFalse);
    });
  });

  group('decideAccount — role', () {
    test('brand-new Google user defaults to traveler', () {
      final d = decideAccount(
        metadata: {'full_name': 'New User'},
        isNewAccount: true,
      );
      expect(d.role, AccountRoles.traveler);
      expect(d.metadataUpdates['role'], AccountRoles.traveler);
    });

    test('brand-new Google user from provider sign-up becomes provider', () {
      final d = decideAccount(
        metadata: {'full_name': 'Hunza Stays'},
        requestedRole: AccountRoles.provider,
        isNewAccount: true,
      );
      expect(d.role, AccountRoles.provider);
      expect(d.metadataUpdates['role'], AccountRoles.provider);
    });

    test('existing account keeps its role whatever tab was used', () {
      final traveler = decideAccount(
        metadata: {'role': 'traveler', 'name': 'T'},
        requestedRole: AccountRoles.provider,
        isNewAccount: true,
      );
      expect(traveler.role, AccountRoles.traveler);
      expect(traveler.metadataUpdates, isEmpty);

      final provider = decideAccount(
        metadata: {'role': 'provider', 'name': 'P'},
        requestedRole: AccountRoles.traveler,
      );
      expect(provider.role, AccountRoles.provider);
      expect(provider.metadataUpdates, isEmpty);
    });

    test('old account without a role is not promoted by the sign-up tab', () {
      final d = decideAccount(
        metadata: {'name': 'Legacy'},
        requestedRole: AccountRoles.provider,
        isNewAccount: false,
      );
      expect(d.role, AccountRoles.traveler);
    });

    test('profile is_provider is honoured when metadata has no role', () {
      final d = decideAccount(
        metadata: {'name': 'P'},
        profile: {'is_provider': true},
      );
      expect(d.role, AccountRoles.provider);
    });

    test('admin from profiles.is_admin; admin is never written to metadata',
        () {
      final d = decideAccount(
        metadata: {'full_name': 'Boss'},
        profile: {'is_admin': true, 'name': 'Boss'},
      );
      expect(d.isAdmin, isTrue);
      expect(d.metadataUpdates.containsKey('role'), isFalse);

      final meta = decideAccount(metadata: {'role': 'admin', 'name': 'A'});
      expect(meta.isAdmin, isTrue);
      expect(meta.metadataUpdates, isEmpty);
    });

    test('a requested role of admin is ignored', () {
      final d = decideAccount(requestedRole: 'admin', isNewAccount: true);
      expect(d.role, AccountRoles.traveler);
    });
  });

  group('isNewlyCreatedAccount', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    test('within the window', () {
      expect(isNewlyCreatedAccount('2026-12-07T11:58:00Z', now), isTrue);
    });
    test('old account or missing date', () {
      expect(isNewlyCreatedAccount('2026-11-01T10:00:00Z', now), isFalse);
      expect(isNewlyCreatedAccount(null, now), isFalse);
      expect(isNewlyCreatedAccount('garbage', now), isFalse);
    });
  });
}
