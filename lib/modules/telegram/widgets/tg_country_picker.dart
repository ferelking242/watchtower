import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/telegram_countries.dart';

/// Searchable country list for the phone login.
Future<TgCountry?> showTgCountryPicker(
  BuildContext context, {
  TgCountry? selected,
}) {
  return showModalBottomSheet<TgCountry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CountrySheet(selected: selected),
  );
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({this.selected});

  final TgCountry? selected;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<TgCountry> get _visible {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return kTgCountries;
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    return kTgCountries
        .where(
          (c) =>
              c.name.toLowerCase().contains(query) ||
              c.iso.toLowerCase() == query ||
              (digits.isNotEmpty && c.dial.startsWith(digits)),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final height = MediaQuery.sizeOf(context).height;

    return SizedBox(
      height: height * 0.82,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Country',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search a country or a code',
                prefixIcon: const Icon(Broken.search_normal, size: 20),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Scrollbar(
              thumbVisibility: true,
              child: ListView.builder(
                itemCount: _visible.length,
                itemBuilder: (context, index) {
                  final country = _visible[index];
                  final isSelected = country.iso == widget.selected?.iso;
                  return ListTile(
                    leading: Text(
                      country.flag,
                      style: const TextStyle(fontSize: 22),
                    ),
                    title: Text(country.name),
                    trailing: Text(
                      '+${country.dial}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isSelected
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    selected: isSelected,
                    onTap: () => Navigator.of(context).pop(country),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
