/// Shared by report preview counts and export so the filters cannot drift.
class ReportFilter {
  static String severity(Map<String,dynamic> pin) {
    final code = pin['quickSeverityCode']?.toString();
    if (const ['A','B','C','D'].contains(code)) return code!;
    return const {'low':'A','medium':'B','high':'C','critical':'D'}[pin['severity']] ?? 'B';
  }
  static bool overdue(Map<String,dynamic> pin, DateTime today) {
    if (pin['resolved'] == true) return false;
    final raw = '${pin['deadline'] ?? ''}'.split('T').first;
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) return false;
    final date = DateTime.tryParse(raw);
    if (date == null || date.toIso8601String().split('T').first != raw) return false;
    return date.isBefore(DateTime(today.year,today.month,today.day));
  }
  static bool matches(Map<String,dynamic> pin,{String team='',String level='',String status='',required DateTime today}) {
    if(team.isNotEmpty && pin['team'] != team) return false;
    if(level.isNotEmpty && severity(pin) != level) return false;
    return switch(status) {
      'open' => pin['resolved'] != true,
      'resolved' => pin['resolved'] == true,
      'overdue' => overdue(pin,today),
      _ => true,
    };
  }
}
