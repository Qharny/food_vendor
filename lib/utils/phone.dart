// Ghana mobile numbers, matched to how the admin dashboard saves a
// vendor's number (+233 plus 9 digits) and how Supabase phone sign-in
// stores it.

/// "+233241234567", or null when [input] isn't a Ghana mobile number.
/// Accepts "024 123 4567", "24 123 4567", "+233 24 123 4567" and so on.
String? toGhanaPhone(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  String local;
  if (digits.length == 12 && digits.startsWith('233')) {
    local = digits.substring(3);
  } else if (digits.length == 10 && digits.startsWith('0')) {
    local = digits.substring(1);
  } else if (digits.length == 9 && !digits.startsWith('0')) {
    local = digits;
  } else {
    return null;
  }
  // Mobile numbers start 2 or 5 after the 0 (024, 054, 020, 050, 027...).
  if (!RegExp(r'^[25]').hasMatch(local)) return null;
  return '+233$local';
}

/// "+233 24 123 4567" for display; anything unexpected is shown as given.
String formatGhanaPhone(String? phone) {
  if (phone == null) return '';
  final e164 = toGhanaPhone(phone);
  if (e164 == null) return phone;
  final d = e164.substring(4);
  return '+233 ${d.substring(0, 2)} ${d.substring(2, 5)} ${d.substring(5)}';
}
