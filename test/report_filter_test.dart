import 'package:flutter_test/flutter_test.dart';
import 'package:sitecam_flutter/report_filter.dart';
import 'package:sitecam_flutter/stamp_style.dart';
void main() {
  final today=DateTime(2026,12,5,14);
  test('deadline due today is not overdue; invalid dates and resolved issues excluded', () {
    for(final d in ['','2026-02-30','2026-12-05','2026-12-06']) {
      expect(ReportFilter.overdue({'deadline':d},today),false);
    }
    expect(ReportFilter.overdue({'deadline':'2026-12-04'},today),true);
    expect(ReportFilter.overdue({'deadline':'2026-12-04','resolved':true},today),false);
  });
  test('combined filters', () {
    final p=<String,dynamic>{'team':'A','severity':'high','deadline':'2026-12-04'};
    expect(ReportFilter.matches(p,team:'A',level:'C',status:'overdue',today:today),true);
    expect(ReportFilter.matches(p,team:'B',level:'C',status:'overdue',today:today),false);
    expect(ReportFilter.matches(p,team:'A',level:'D',status:'overdue',today:today),false);
    expect(ReportFilter.matches(p,status:'resolved',today:today),false);
  });
  test('stamp defaults and all bit combinations', () {
    expect(StampStyle.safeMask(-1),127);expect(StampStyle.safeMask(128),127);
    expect(StampStyle.safeScale(1),70);expect(StampStyle.safeScale(500),120);
    for(var mask=0;mask<128;mask++){for(final bit in StampStyle.fields.keys){expect(StampStyle.has(mask,bit),mask~/bit%2==1);}}
  });
}
