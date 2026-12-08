import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'auth_header.dart';
import 'autocomplete_search_field.dart';
import 'glass_card.dart';
import 'glass_text_field.dart';
import 'mock_data.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'suggestions_screen.dart';

/// Screen 1 of the planning flow.
/// Traveler picks 2–3 destinations, sets dates, group size and budget.
class TripPlanScreen extends StatefulWidget {
  const TripPlanScreen({super.key});

  @override
  State<TripPlanScreen> createState() => _TripPlanScreenState();
}

class _TripPlanScreenState extends State<TripPlanScreen> {

  final Set<String> _selectedDests = {};
  DateTime? _startDate;
  DateTime? _endDate;
  int _groupSize = 2;
  final _budgetController = TextEditingController();

  @override
  void dispose() {
    _budgetController.dispose();
    super.dispose();
  }

  bool get _canContinue {
    if (_selectedDests.isEmpty || _selectedDests.length > 3) return false;
    if (_startDate == null || _endDate == null) return false;
    if (!_endDate!.isAfter(_startDate!)) return false;
    final budget = int.tryParse(_budgetController.text.trim()) ?? 0;
    return budget >= 1000;
  }

  String get _buttonLabel {
    if (_selectedDests.isEmpty) return 'Select at least one destination';
    if (_selectedDests.length > 3) return 'Select at most 3 destinations';
    if (_startDate == null || _endDate == null) return 'Choose trip dates';
    if (!_endDate!.isAfter(_startDate!)) return 'End date must be after start';
    final budget = int.tryParse(_budgetController.text.trim()) ?? 0;
    if (budget < 1000) return 'Enter a budget (min PKR 1,000)';
    return 'Find matching options';
  }

  Future<void> _pickStart() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      initialDate: _startDate ?? DateTime.now().add(const Duration(days: 7)),
      builder: _datepickerTheme,
    );
    if (date != null && mounted) {
      setState(() {
        _startDate = date;
        if (_endDate != null && !_endDate!.isAfter(date)) {
          _endDate = null;
        }
      });
    }
  }

  Future<void> _pickEnd() async {
    final firstDate =
        _startDate?.add(const Duration(days: 1)) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 60)),
      initialDate: _endDate ??
          firstDate.add(Duration(days: _selectedDests.length.clamp(1, 3) * 2)),
      builder: _datepickerTheme,
    );
    if (date != null && mounted) setState(() => _endDate = date);
  }

  Widget _datepickerTheme(BuildContext context, Widget? child) {
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.dark(
          primary: AppColors.summitGold,
          onPrimary: AppColors.deepNight,
          surface: AppColors.midnight,
          onSurface: AppColors.textOnDark,
        ),
      ),
      child: child!,
    );
  }

  void _search() {
    if (!_canContinue) return;
    FocusScope.of(context).unfocus();
    final req = TripRequirements(
      destinations: _selectedDests.toList(),
      startDate: _startDate!,
      endDate: _endDate!,
      groupSize: _groupSize,
      budgetPkr: int.parse(_budgetController.text.trim()),
    );
    Navigator.of(context).push<void>(
      SmoothPageRoute(builder: (_) => SuggestionsScreen(requirements: req)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MountainBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              20 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GlassCard(
                  strong: true,
                  padding: EdgeInsets.all(20),
                  child: AuthHeader(
                    eyebrow: 'New trip',
                    title: 'Plan your trip',
                    subtitle:
                        "Choose up to 3 destinations, set your dates and budget "
                        "and we'll show what fits.",
                  ),
                ),
                const SizedBox(height: 24),

                // ── Destinations ───────────────────────────
                GlassCard(
                  strong: true,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('DESTINATIONS', style: AppTheme.label),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.glassFillStrong,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${_selectedDests.length}/3',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AutocompleteSearchField(
                        fieldKey: const ValueKey('trip_dest_search'),
                        hint: _selectedDests.length >= 3
                            ? 'Remove one to add another'
                            : 'Search destinations…',
                        icon: Icons.place_outlined,
                        clearOnSelect: true,
                        dense: true,
                        suggestions: () => kAllDestinations.map((d) =>
                            SearchSuggestion(d,
                                subtitle: _selectedDests.contains(d)
                                    ? 'Already added'
                                    : null,
                                icon: _selectedDests.contains(d)
                                    ? Icons.check_circle_outline
                                    : Icons.place_outlined)),
                        onSelected: (s) {
                          if (_selectedDests.contains(s.label)) return;
                          if (_selectedDests.length >= 3) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'You can choose up to 3 destinations')));
                            return;
                          }
                          setState(() => _selectedDests.add(s.label));
                        },
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: kAllDestinations.map((dest) {
                          final selected = _selectedDests.contains(dest);
                          final closures =
                              MockStore.closuresFor(dest)
                                  .where((c) => c.isActive || c.isUpcoming)
                                  .toList();
                          final hasWarning = closures.isNotEmpty;

                          return FilterChip(
                            selected: selected,
                            onSelected: (on) {
                              setState(() {
                                if (on) {
                                  if (_selectedDests.length < 3) {
                                    _selectedDests.add(dest);
                                  }
                                } else {
                                  _selectedDests.remove(dest);
                                }
                              });
                            },
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(dest),
                                if (hasWarning) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.warning_amber_rounded,
                                      size: 14,
                                      color: Color(0xFFE9A82C)),
                                ],
                              ],
                            ),
                            backgroundColor: AppColors.glassFill,
                            selectedColor: AppColors.summitGold,
                            checkmarkColor: AppColors.deepNight,
                            labelStyle: TextStyle(
                              color: selected
                                  ? AppColors.deepNight
                                  : AppColors.textOnDark,
                              fontWeight: FontWeight.w600,
                            ),
                            side: BorderSide(
                              color: selected
                                  ? AppColors.summitGold
                                  : AppColors.glassBorder,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          );
                        }).toList(),
                      ),
                      // Closure warnings for selected destinations
                      ..._selectedDests.expand((dest) {
                        final cls = MockStore.closuresFor(dest)
                            .where((c) => c.isActive || c.isUpcoming)
                            .toList();
                        if (cls.isEmpty) return <Widget>[];
                        return [
                          const SizedBox(height: 10),
                          for (final c in cls)
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0x1AE9A82C),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: const Color(0x55E9A82C)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded,
                                      size: 16, color: Color(0xFFE9A82C)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${c.route}: ${c.reason}',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.textMuted,
                                          height: 1.4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ];
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ── Dates ──────────────────────────────────
                GlassCard(
                  strong: true,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('TRIP DATES', style: AppTheme.label),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _DateButton(
                              label: 'Start date',
                              date: _startDate,
                              icon: Icons.flight_takeoff_rounded,
                              onTap: _pickStart,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DateButton(
                              label: 'End date',
                              date: _endDate,
                              icon: Icons.flight_land_rounded,
                              onTap: _pickEnd,
                            ),
                          ),
                        ],
                      ),
                      if (_startDate != null && _endDate != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.glassFill,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${_endDate!.difference(_startDate!).inDays} nights'
                            ' · approx. '
                            '${(_endDate!.difference(_startDate!).inDays / _selectedDests.length.clamp(1, 3)).ceil()} '
                            'nights per destination',
                            style: const TextStyle(
                                fontSize: 12.5, color: AppColors.textMuted),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ── Group size ─────────────────────────────
                GlassCard(
                  strong: true,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('GROUP SIZE', style: AppTheme.label),
                      const SizedBox(height: 12),
                      _GroupStepper(
                        value: _groupSize,
                        onChanged: (v) => setState(() => _groupSize = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ── Budget ─────────────────────────────────
                GlassCard(
                  strong: true,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('TOTAL BUDGET', style: AppTheme.label),
                      const SizedBox(height: 12),
                      GlassTextField(
                        label: 'Budget (PKR)',
                        icon: Icons.payments_outlined,
                        hint: 'e.g. 50000',
                        controller: _budgetController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: false),
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _search(),
                        validator: (v) {
                          final b = int.tryParse(v?.trim() ?? '') ?? 0;
                          if (b < 1000) return 'Enter at least PKR 1,000';
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Covers accommodation, transport and food for the whole group.',
                        style: AppTheme.body,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _budgetController,
                  builder: (_, __, ___) => PrimaryButton(
                    label: _buttonLabel,
                    icon: _canContinue ? Icons.search_rounded : null,
                    onPressed: _canContinue ? _search : null,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.date,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final DateTime? date;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: date != null
                ? AppColors.summitGold
                : AppColors.glassBorder,
          ),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 18,
                color: date != null
                    ? AppColors.summitGold
                    : AppColors.textFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.toUpperCase(),
                      style: AppTheme.label.copyWith(fontSize: 10)),
                  const SizedBox(height: 2),
                  Text(
                    date == null ? 'Choose' : formatDate(date!),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: date == null
                          ? AppColors.textFaint
                          : AppColors.textOnDark,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupStepper extends StatelessWidget {
  const _GroupStepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.group_outlined,
            color: AppColors.textFaint, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '$value ${value == 1 ? 'person' : 'people'}',
            style: const TextStyle(
                fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.glassFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed:
                    value > 1 ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove_rounded, size: 18),
                tooltip: 'Fewer people',
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('$value',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
              ),
              IconButton(
                onPressed:
                    value < 20 ? () => onChanged(value + 1) : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                tooltip: 'More people',
              ),
            ],
          ),
        ),
      ],
    );
  }
}
