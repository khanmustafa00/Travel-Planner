import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'search_suggestions.dart';

export 'search_suggestions.dart';

/// A search box that lists matching suggestions in a dropdown right below it
/// as you type. Matching is case-insensitive ([matchSuggestions]).
///
/// Tap a suggestion, or use ↑ / ↓ and Enter (web / desktop), to pick it.
/// Escape closes the list. The ✕ button clears the text. When nothing matches
/// a "No matches" row is shown instead of an empty gap.
class AutocompleteSearchField extends StatefulWidget {
  const AutocompleteSearchField({
    super.key,
    required this.suggestions,
    required this.onSelected,
    this.controller,
    this.focusNode,
    this.label,
    this.hint = 'Search…',
    this.icon = Icons.search_rounded,
    this.onChanged,
    this.onCleared,
    this.clearOnSelect = false,
    this.extraSuggestion,
    this.limit = 8,
    this.fieldKey,
    this.radius = 14,
    this.dense = false,
  });

  /// Everything that can be suggested. Called on each keystroke, so it can
  /// read live data.
  final Iterable<SearchSuggestion> Function() suggestions;

  final ValueChanged<SearchSuggestion> onSelected;

  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// Optional caption above the field, uppercased like [GlassTextField].
  final String? label;
  final String hint;
  final IconData icon;

  /// Every text change (including clearing).
  final ValueChanged<String>? onChanged;

  /// The ✕ button was pressed.
  final VoidCallback? onCleared;

  /// Empty the field after a pick (e.g. "add destination" pickers).
  final bool clearOnSelect;

  /// An extra row appended after the matches for the current query, e.g.
  /// "Request to add …". Return null for none.
  final SearchSuggestion? Function(String query, List<SearchSuggestion> matches)?
      extraSuggestion;

  final int limit;

  /// Key put on the inner TextField (tests, walkthrough spotlights).
  final Key? fieldKey;
  final double radius;
  final bool dense;

  @override
  State<AutocompleteSearchField> createState() =>
      _AutocompleteSearchFieldState();
}

class _AutocompleteSearchFieldState extends State<AutocompleteSearchField> {
  TextEditingController? _ownController;
  FocusNode? _ownFocus;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void dispose() {
    _ownController?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  List<SearchSuggestion> _optionsFor(String query) {
    if (query.trim().isEmpty) return const [];
    final matches =
        matchSuggestions(query, widget.suggestions(), limit: widget.limit);
    final extra = widget.extraSuggestion?.call(query.trim(), matches);
    final all = [...matches, if (extra != null) extra];
    return all.isEmpty ? [SearchSuggestion.noMatch(query.trim())] : all;
  }

  void _select(SearchSuggestion s) {
    if (!s.selectable) return;
    widget.onSelected(s);
    if (widget.clearOnSelect) {
      // After RawAutocomplete has finished writing the label into the field.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.clear();
        widget.onChanged?.call('');
      });
    } else {
      widget.onChanged?.call(_controller.text);
    }
  }

  void _clear() {
    _controller.clear();
    widget.onChanged?.call('');
    widget.onCleared?.call();
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(widget.radius),
      borderSide: const BorderSide(color: AppColors.glassBorder),
    );

    final field = RawAutocomplete<SearchSuggestion>(
      textEditingController: _controller,
      focusNode: _focus,
      optionsBuilder: (value) => _optionsFor(value.text),
      displayStringForOption: (s) => switch (s.kind) {
        SuggestionKind.noMatch => _controller.text,
        _ => s.label,
      },
      onSelected: _select,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
          TextField(
        key: widget.fieldKey,
        controller: controller,
        focusNode: focusNode,
        onChanged: widget.onChanged,
        onSubmitted: (_) => onFieldSubmitted(),
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: AppColors.textOnDark),
        cursorColor: AppColors.summitGold,
        decoration: InputDecoration(
          isDense: widget.dense,
          hintText: widget.hint,
          hintStyle:
              const TextStyle(color: AppColors.textFaint, fontSize: 13.5),
          prefixIcon: Icon(widget.icon, color: AppColors.textFaint, size: 20),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, value, __) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    key: const ValueKey('search_clear'),
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: AppColors.textFaint),
                    onPressed: _clear,
                  ),
          ),
          filled: true,
          fillColor: AppColors.glassFill,
          contentPadding: EdgeInsets.symmetric(
              horizontal: 12, vertical: widget.dense ? 12 : 14),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(widget.radius),
            borderSide: const BorderSide(color: AppColors.summitGold),
          ),
        ),
      ),
      optionsViewBuilder: (context, onSelected, options) =>
          _SuggestionList(options: options.toList(), onSelected: onSelected),
    );

    if (widget.label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label!.toUpperCase(), style: AppTheme.label),
        const SizedBox(height: 7),
        field,
      ],
    );
  }
}

class _SuggestionList extends StatelessWidget {
  const _SuggestionList({required this.options, required this.onSelected});

  final List<SearchSuggestion> options;
  final AutocompleteOnSelected<SearchSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    final highlighted = AutocompleteHighlightedOption.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Material(
        key: const ValueKey('search_suggestions'),
        color: AppColors.midnight,
        elevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.glassBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 4),
            shrinkWrap: true,
            itemCount: options.length,
            itemBuilder: (context, i) {
              final s = options[i];
              final active = i == highlighted && s.selectable;
              final isRequest = s.kind == SuggestionKind.request;
              final color = !s.selectable
                  ? AppColors.textFaint
                  : isRequest
                      ? AppColors.summitGold
                      : AppColors.textOnDark;
              return InkWell(
                onTap: s.selectable ? () => onSelected(s) : null,
                child: Container(
                  color: active ? AppColors.glacier : null,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(s.icon,
                          size: 18,
                          color: s.selectable
                              ? AppColors.summitGold
                              : AppColors.textFaint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isRequest ? 'Request to add "${s.label}"' : s.label,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            if (s.subtitle != null && !isRequest)
                              Text(s.subtitle!,
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted)),
                            if (isRequest)
                              const Text(
                                'Added to your listing now. Visible globally after admin approval.',
                                style: TextStyle(
                                    fontSize: 11, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
