/// Dates and times as they are written everywhere in the app (grondwet 8):
/// *Friday 27 November 2026*, *20:05*, whatever the computer is set to.
library;

const List<String> weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The day of [date], in full: *Friday 27 November 2026*.
String dayOf(DateTime date) => '${weekdays[date.weekday - 1]} ${dateOf(date)}';

/// The day of [date] without that of the week: *27 November 2026*.
String dateOf(DateTime date) =>
    '${date.day} ${months[date.month - 1]} ${date.year}';

/// The time of [date]: *20:05*, *08:05*.
String timeOf(DateTime date) => clock(date.hour, date.minute);

/// [hour] and [minute] as a clock shows them.
String clock(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
