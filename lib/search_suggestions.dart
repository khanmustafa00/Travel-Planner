import 'package:flutter/material.dart';

/// One entry in a typeahead dropdown.
@immutable
class SearchSuggestion {
  const SearchSuggestion(
    this.label, {
    this.subtitle,
    this.icon = Icons.place_outlined,
    this.kind = SuggestionKind.option,
  });

  /// "No matches" row: shown, but selecting it does nothing.
  const SearchSuggestion.noMatch(String query)
      : label = 'No matches for "$query"',
        subtitle = null,
        icon = Icons.search_off_rounded,
        kind = SuggestionKind.noMatch;

  /// "Request to add …" row in the provider destination pickers.
  const SearchSuggestion.request(String name)
      : label = name,
        subtitle = 'Request to add this destination',
        icon = Icons.add_location_alt_outlined,
        kind = SuggestionKind.request;

  final String label;
  final String? subtitle;
  final IconData icon;
  final SuggestionKind kind;

  bool get selectable => kind != SuggestionKind.noMatch;

  @override
  bool operator ==(Object other) =>
      other is SearchSuggestion &&
      other.label == label &&
      other.subtitle == subtitle &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(label, subtitle, kind);

  @override
  String toString() => label;
}

enum SuggestionKind { option, request, noMatch }

/// How well [label] matches [query]: 0 = starts with it, 1 = a word starts
/// with it, 2 = contains it (only for queries of 2+ characters), null = no
/// match. Case-insensitive; surrounding spaces in [query] are ignored.
int? matchRank(String label, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return null;
  final l = label.toLowerCase();
  if (l.startsWith(q)) return 0;
  final words = l.split(RegExp(r'[\s\-/(),·]+'));
  if (words.any((w) => w.startsWith(q))) return 1;
  if (q.length >= 2 && l.contains(q)) return 2;
  return null;
}

/// The [options] that match [query], best first (prefix matches, then word
/// starts, then substrings), keeping the original order within each rank.
/// Duplicate labels (ignoring case) are dropped. An empty query gives all
/// options when [showAllWhenEmpty] is set, otherwise none.
List<SearchSuggestion> matchSuggestions(
  String query,
  Iterable<SearchSuggestion> options, {
  int limit = 8,
  bool showAllWhenEmpty = false,
}) {
  final seen = <String>{};
  final unique = <SearchSuggestion>[
    for (final o in options)
      if (seen.add('${o.label.toLowerCase()}|${o.subtitle ?? ''}')) o,
  ];
  if (query.trim().isEmpty) {
    return showAllWhenEmpty ? unique.take(limit).toList() : const [];
  }
  final ranked = <(int, int, SearchSuggestion)>[];
  for (var i = 0; i < unique.length; i++) {
    final r = matchRank(unique[i].label, query);
    if (r != null) ranked.add((r, i, unique[i]));
  }
  ranked.sort((a, b) =>
      a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return ranked.take(limit).map((e) => e.$3).toList();
}

/// Plain-string convenience over [matchSuggestions].
List<String> matchStrings(String query, Iterable<String> options,
        {int limit = 8}) =>
    matchSuggestions(query, options.map(SearchSuggestion.new), limit: limit)
        .map((s) => s.label)
        .toList();
