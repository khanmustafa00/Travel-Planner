import 'package:flutter/material.dart';

/// The two roles that can self-register.
///
/// Admin accounts are provisioned internally and sign in through a separate
/// entry point, so admin is deliberately NOT in this enum.
enum UserRole {
  traveler(
    label: 'Traveler',
    tagline: 'I am planning a trip',
    description:
        'Enter your group size, dates and budget, then compare stays, food '
        'and transport as one budget-checked itinerary you can save offline.',
    icon: Icons.backpack_outlined,
  ),
  serviceProvider(
    label: 'Service Provider',
    tagline: 'I have rooms or vehicles to list',
    description: 'List your guesthouse, jeeps or coach service, set peak and '
        'off-season rates, and keep your availability accurate for travelers.',
    icon: Icons.storefront_outlined,
  );

  const UserRole({
    required this.label,
    required this.tagline,
    required this.description,
    required this.icon,
  });

  final String label;
  final String tagline;
  final String description;
  final IconData icon;
}

/// Business categories a provider can register under.
const List<String> kProviderCategories = <String>[
  'Guesthouse / Hotel',
  'Jeep Operator',
  'Coach / Van Service',
  'Restaurant / Dhaba',
  'Local Guide',
];
