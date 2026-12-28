/// Helpers that keep one display name linked to one contact.
String normalizeContactName(String input) => input
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[.,!?;:"()\[\]\-_/\\]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String cleanContactName(String input) =>
    input.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Same person typed as "Ramesh", "ramesh" or " RAMESH  " gets one ID.
String contactKey(String input) => normalizeContactName(input);
