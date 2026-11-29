import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/date_format_state_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';

String dateFormat(
  String? timestamp, {
  required WidgetRef ref,
  required BuildContext context,
  String? stringDate,
  bool forHistoryValue = false,
  bool useRelativeTimesTamps = true,
  String dateFormat = "",
  bool showHOURorMINUTE = false,
  bool showInDaysFuture = false,
}) {
  final l10n = l10nLocalizations(context)!;
  final locale = currentLocale(context);
  final relativeTimestamps = ref.read(relativeTimesTampsStateProvider);
  final dateFrmt = ref.read(dateFormatStateProvider);
  final dateTime = stringDate != null
      ? DateTime.tryParse(stringDate)
      : parseExtensionDate(timestamp);
  // Extensions do not all send epoch milliseconds: some send seconds, an ISO
  // date, or text the site already formatted ("2 jours"). Show the raw value
  // instead of throwing inside a chapter row.
  if (dateTime == null) {
    final raw = (stringDate ?? timestamp ?? '').trim();
    // `new Date(null).getTime()` serialises to "0" in JS extensions.
    return raw == '0' ? '' : raw;
  }
  stringDate = null;
  final date = DateTime(dateTime.year, dateTime.month, dateTime.day);
  if (stringDate == null) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final twoDaysAgo = DateTime(now.year, now.month, now.day - 2);
    final threeDaysAgo = DateTime(now.year, now.month, now.day - 3);
    final fourDaysAgo = DateTime(now.year, now.month, now.day - 4);
    final fiveDaysAgo = DateTime(now.year, now.month, now.day - 5);
    final sixDaysAgo = DateTime(now.year, now.month, now.day - 6);
    final aWeekAgo = DateTime(now.year, now.month, now.day - 7);
    final formatter = DateFormat(
      dateFormat.isEmpty ? dateFrmt : dateFormat,
      locale.toLanguageTag(),
    );

    if (date == today && useRelativeTimesTamps && relativeTimestamps != 0) {
      if (showHOURorMINUTE) {
        final difference = now.difference(dateTime);
        if (difference.inMinutes < 60) {
          return switch (difference.inMinutes) {
            0 => l10n.now,
            1 => l10n.n_minute_ago(difference.inMinutes),
            _ => l10n.n_minutes_ago(difference.inMinutes),
          };
        } else if (difference.inHours < 24) {
          return switch (difference.inHours) {
            1 => l10n.n_hour_ago(difference.inHours),
            _ => l10n.n_hours_ago(difference.inHours),
          };
        }
      }

      return l10n.today;
    } else if (date == yesterday &&
        useRelativeTimesTamps &&
        relativeTimestamps != 0) {
      return l10n.yesterday;
    } else if (useRelativeTimesTamps && relativeTimestamps == 2) {
      if (date.isAfter(twoDaysAgo) ||
          date.isAfter(twoDaysAgo) ||
          date.isAfter(threeDaysAgo) ||
          date.isAfter(fourDaysAgo) ||
          date.isAfter(fiveDaysAgo) ||
          date.isAfter(sixDaysAgo) ||
          date.isAfter(aWeekAgo)) {
        final difference = today.difference(date).inDays.abs();
        return switch (difference) {
          1 =>
            showInDaysFuture
                ? l10n.in_n_day(difference)
                : l10n.n_day_ago(difference),
          != 7 =>
            showInDaysFuture
                ? l10n.in_n_days(difference)
                : l10n.n_days_ago(difference),
          _ => showInDaysFuture ? l10n.next_week : l10n.a_week_ago,
        };
      }
    }
    return forHistoryValue
        ? DateTime(dateTime.year, dateTime.month, dateTime.day).toString()
        : formatter.format(date);
  }
  return date.toString();
}

/// Parses the `dateUpload` value an extension sends.
///
/// Most sources send epoch milliseconds, a few send epoch seconds, some send an
/// ISO date or `dd/MM/yyyy`, and a handful send text the site already formatted
/// ("2 jours"). Returns null when nothing can be parsed so the caller can show
/// the raw string instead of throwing inside a list row.
DateTime? parseExtensionDate(String? value) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) return null;
  if (raw.length >= 9) {
    final epoch = int.tryParse(raw);
    if (epoch != null) {
      final millis = epoch.abs() < 100000000000 ? epoch * 1000 : epoch;
      try {
        return DateTime.fromMillisecondsSinceEpoch(millis);
      } on Object {
        return null;
      }
    }
  }
  final dayFirst = RegExp(r'^(\d{1,2})[/.](\d{1,2})[/.](\d{2,4})$').firstMatch(raw);
  if (dayFirst != null) {
    final year = int.parse(dayFirst.group(3)!);
    return DateTime.tryParse(
      '${year < 100 ? 2000 + year : year}-'
      '${dayFirst.group(2)!.padLeft(2, '0')}-'
      '${dayFirst.group(1)!.padLeft(2, '0')}',
    );
  }
  return DateTime.tryParse(raw);
}

String dateFormatHour(String timestamp, BuildContext context) {
  final locale = currentLocale(context);
  final dateTime = DateTime.fromMillisecondsSinceEpoch(int.parse(timestamp));

  return DateFormat.Hm(locale.toLanguageTag()).format(dateTime);
}

List<String> dateFormatsList = [
  "M/d/y",
  "MM/dd/yy",
  "dd/MM/yy",
  "yyyy-MM-dd",
  "dd MMM yyyy",
  "MMM dd, yyyy",
];

List<String> relativeTimestampsList(BuildContext context) {
  final l10n = l10nLocalizations(context)!;
  return [
    l10n.off,
    l10n.relative_timestamp_short,
    l10n.relative_timestamp_long,
  ];
}
