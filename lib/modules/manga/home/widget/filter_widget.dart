import 'package:flutter/material.dart';
import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/eval/model/filter.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class FilterWidget extends StatelessWidget {
  final List<dynamic> filterList;
  final Function(List<dynamic>) onChanged;
  final WidgetBuilder? customBuilder;
  final WidgetBuilder? footerBuilder;

  const FilterWidget({
    super.key,
    required this.onChanged,
    required this.filterList,
    this.footerBuilder,
  }) : customBuilder = null;

  /// Reusable container mode for screens whose filters are backed by
  /// application-specific state rather than extension filter models.
  const FilterWidget.custom({
    super.key,
    required WidgetBuilder builder,
  }) : filterList = const <dynamic>[],
       onChanged = _ignoreChanges,
       customBuilder = builder,
       footerBuilder = null;

  static void _ignoreChanges(List<dynamic> _) {}

  static int _safeIndex(int index, int length) {
    if (length == 0) return -1;
    if (index < 0) return 0;
    if (index >= length) return length - 1;
    return index;
  }

  @override
  Widget build(BuildContext context) {
    final customBuilder = this.customBuilder;
    if (customBuilder != null) return customBuilder(context);

    return SuperListView.builder(
      padding: const EdgeInsets.all(0),
      itemCount: filterList.length + (footerBuilder == null ? 0 : 1),
      primary: false,
      shrinkWrap: true,
      itemBuilder: (context, idx) {
        if (idx == filterList.length) {
          return footerBuilder!(context);
        }

        final filterState = filterList[idx];
        Widget? widget;
        if (filterState is TextFilter) {
          widget = SeachFormTextFieldWidget(
            text: filterState.state,
            onChanged: (val) {
              filterList[idx] = filterState..state = val;
              onChanged(filterList);
            },
            labelText: filterState.name,
          );
        } else if (filterState is HeaderFilter) {
          widget = ListTile(dense: true, title: Text(filterState.name));
        } else if (filterState is SeparatorFilter) {
          widget = const Divider();
        } else if (filterState is TriStateFilter) {
          final state = filterState.state;
          widget = CheckboxListTile(
            dense: true,
            value: switch (state) {
              0 => false,
              1 => true,
              _ => null,
            },
            onChanged: (value) {
              filterList[idx] = filterState
                ..state = switch (value) {
                  null => 2,
                  true => 1,
                  _ => 0,
                };
              onChanged(filterList);
            },
            title: Text(filterState.name),
            controlAffinity: ListTileControlAffinity.leading,
            tristate: true,
          );
        } else if (filterState is CheckBoxFilter) {
          widget = CheckboxListTile(
            dense: true,
            value: filterState.state,
            onChanged: (value) {
              filterList[idx] = filterState..state = value!;
              onChanged(filterList);
            },
            title: Text(filterState.name),
            controlAffinity: ListTileControlAffinity.leading,
          );
        } else if (filterState is GroupFilter) {
          final isTagGroup = filterState.state.isNotEmpty &&
              filterState.state.every((e) => e is TriStateFilter);
          if (isTagGroup) {
            widget = TagChipsGroup(
              title: filterState.name,
              tags: filterState.state.cast<TriStateFilter>(),
              onChanged: (newTags) {
                filterState.state = newTags;
                onChanged(filterList);
              },
            );
          } else {
            widget = ExpansionTile(
              title: Text(filterState.name, style: const TextStyle(fontSize: 13)),
              children: [
                FilterWidget(
                  filterList: filterState.state,
                  onChanged: (values) {
                    filterState.state = values;
                    onChanged(filterList);
                  },
                ),
              ],
            );
          }
        } else if (filterState is SortFilter) {
          final ascending = filterState.state.ascending;
          final selectedIndex = _safeIndex(
            filterState.state.index,
            filterState.values.length,
          );
          widget = ExpansionTile(
            title: Text(filterState.name, style: const TextStyle(fontSize: 13)),
            children: [
              for (var valueIndex = 0;
                  valueIndex < filterState.values.length;
                  valueIndex++)
                Builder(
                  builder: (context) {
                    final value = filterState.values[valueIndex];
                    final selected = valueIndex == selectedIndex;
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        ascending
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        color: selected ? null : Colors.transparent,
                      ),
                      title: Text(value.name.toString()),
                      onTap: () {
                        if (selected) {
                          filterState.state.ascending = !ascending;
                        } else {
                          filterState.state.index = valueIndex;
                        }
                        filterList[idx] = filterState;
                        onChanged(filterList);
                      },
                    );
                  },
                ),
            ],
          );
        } else if (filterState is SelectFilter) {
          // Replace the cramped DropdownButton (which used to overflow
          // off-screen for filters with many values, e.g. xnxx Category
          // with 170+ entries) with a tile that opens a centred,
          // scrollable, searchable picker sheet.
          final selectedIndex = _safeIndex(
            filterState.state,
            filterState.values.length,
          );
          if (selectedIndex < 0) {
            widget = ListTile(
              dense: true,
              enabled: false,
              title: Text(
                filterState.name,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: const Text('—'),
            );
          } else {
            final current = filterState.values[selectedIndex];
            widget = ListTile(
              dense: true,
              title: Text(
                filterState.name,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                current.name.toString(),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.keyboard_arrow_down, size: 18),
              onTap: () async {
                final picked = await showModalBottomSheet<int>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  showDragHandle: true,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                  builder: (_) => _SelectFilterPickerSheet(
                    title: filterState.name,
                    values: filterState.values
                        .map<String>((e) => e.name.toString())
                        .toList(),
                    selected: selectedIndex,
                  ),
                );
                if (picked != null) {
                  filterState.state = picked;
                  onChanged(filterList);
                }
              },
            );
          }
        }
        return widget ?? const SizedBox.shrink();
      },
    );
  }
}

class SeachFormTextFieldWidget extends StatefulWidget {
  final String labelText;
  final String text;
  final Function(String) onChanged;
  const SeachFormTextFieldWidget({
    super.key,
    required this.text,
    required this.onChanged,
    required this.labelText,
  });

  @override
  State<SeachFormTextFieldWidget> createState() =>
      _SeachFormTextFieldWidgetState();
}

class _SeachFormTextFieldWidgetState extends State<SeachFormTextFieldWidget> {
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  late final _controller = TextEditingController(text: widget.text);
  @override
  Widget build(BuildContext context) {
    if (widget.text.isEmpty) {
      _controller.clear();
    }
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: isTvUi(context)
          ? TvSearchEntry(
              controller: _controller,
              hint: widget.labelText,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              accentColor: context.primaryColor,
              outlineColor: context.secondaryColor,
              onChanged: widget.onChanged,
            )
          : TextField(
              controller: _controller,
              onChanged: widget.onChanged,
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: context.secondaryColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: context.primaryColor),
                ),
                border: const OutlineInputBorder(borderSide: BorderSide()),
                labelText: widget.labelText,
              ),
            ),
    );
  }
}

/// Centered, scrollable, searchable picker for SelectFilter values.
/// Returns the selected index when the user taps an item.
class _SelectFilterPickerSheet extends StatefulWidget {
  final String title;
  final List<String> values;
  final int selected;
  const _SelectFilterPickerSheet({
    required this.title,
    required this.values,
    required this.selected,
  });

  @override
  State<_SelectFilterPickerSheet> createState() =>
      _SelectFilterPickerSheetState();
}

class _SelectFilterPickerSheetState extends State<_SelectFilterPickerSheet> {
  String _query = '';
  final _pickerController = TextEditingController();

  @override
  void dispose() {
    _pickerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final query = _query.trim().toLowerCase();
    final filtered = <(int, String)>[];
    for (var i = 0; i < widget.values.length; i++) {
      final name = widget.values[i];
      if (query.isEmpty || name.toLowerCase().contains(query)) {
        filtered.add((i, name));
      }
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      '${filtered.length}/${widget.values.length}',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: isTvUi(context)
                    ? TvSearchEntry(
                        controller: _pickerController,
                        hint: context.l10n.common_search_hint,
                        foregroundColor: cs.onSurface,
                        accentColor: cs.primary,
                        onChanged: (v) => setState(() => _query = v),
                      )
                    : TextField(
                        autofocus: false,
                        decoration: InputDecoration(
                          hintText: context.l10n.common_search_hint,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No match',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final (idx, name) = filtered[i];
                          final selected = idx == widget.selected;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              selected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 20,
                              color: selected ? cs.primary : null,
                            ),
                            title: Text(
                              name,
                              style: TextStyle(
                                fontSize: 14,
                                color: selected ? cs.primary : null,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            onTap: () => Navigator.of(context).pop(idx),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Aidoku/MangaDex-style tag chip grid with 3-state include/exclude cycling.
/// Tap once → include (green), tap again → exclude (red), tap again → clear.
class TagChipsGroup extends StatelessWidget {
  final String title;
  final List<TriStateFilter> tags;
  final Function(List<TriStateFilter>) onChanged;

  const TagChipsGroup({
    super.key,
    required this.title,
    required this.tags,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final includedCount = tags.where((t) => t.state == 1).length;
    final excludedCount = tags.where((t) => t.state == 2).length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (includedCount + excludedCount > 0) ...[
                  const SizedBox(width: 8),
                  if (includedCount > 0)
                    _CountBadge(count: includedCount, color: Colors.green),
                  if (includedCount > 0 && excludedCount > 0)
                    const SizedBox(width: 4),
                  if (excludedCount > 0)
                    _CountBadge(count: excludedCount, color: Colors.red),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: tags.map((tag) {
                final state = tag.state;
                final Color bg;
                final Color fg;
                final Color border;
                switch (state) {
                  case 1:
                    bg = Colors.green.withValues(alpha: 0.18);
                    fg = Colors.green.shade700;
                    border = Colors.green;
                  case 2:
                    bg = Colors.red.withValues(alpha: 0.18);
                    fg = Colors.red.shade700;
                    border = Colors.red;
                  default:
                    bg = cs.surfaceContainerHighest.withValues(alpha: 0.6);
                    fg = cs.onSurface;
                    border = cs.onSurface.withValues(alpha: 0.18);
                }
                return GestureDetector(
                  onTap: () {
                    final next = (state + 1) % 3;
                    final newTags = tags
                        .map((t) => t == tag
                            ? TriStateFilter(
                                t.type, t.name, t.value, t.typeName,
                                state: next,
                              )
                            : t)
                        .toList();
                    onChanged(newTags);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border, width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (state == 1)
                          Icon(Icons.add_circle_rounded,
                              size: 14, color: fg)
                        else if (state == 2)
                          Icon(Icons.remove_circle_rounded,
                              size: 14, color: fg),
                        if (state != 0) const SizedBox(width: 4),
                        Text(
                          tag.name,
                          style: TextStyle(
                            fontSize: 13,
                            color: fg,
                            fontWeight: state == 0
                                ? FontWeight.w400
                                : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  final Color color;
  const _CountBadge({required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
