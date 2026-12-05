import 'package:flutter_test/flutter_test.dart';
import 'package:sitecam_flutter/capture_number.dart';
void main(){
  test('pin 1 always stamps 1, independent of prior camera count',(){
    for(final previous in [0,1,24,1000]){
      final number=CaptureNumber.next(previous,pinCode:'1');
      expect(number.label,'1');expect(number.count,1);expect(number.sequence,previous);
    }
  });
  test('normal camera counter continues; other pins and leading zero',(){
    expect(CaptureNumber.next(15).label,'16');
    expect(CaptureNumber.next(15,pinCode:'25').count,25);
    expect(CaptureNumber.next(15,pinCode:'007').label,'007');
    expect(CaptureNumber.next(15,pinCode:'A-1').label,'A-1');
  });
}
