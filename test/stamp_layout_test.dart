import 'package:flutter_test/flutter_test.dart';
import '../lib/stamp_layout.dart';
void main(){
  test('legacy defaults and immutable snapshot',(){
    final old=StampLayout.decode(null);
    expect(old.x,0);expect(old.y,1);expect(old.badgeX,1);expect(old.badgeY,0);
    final newStyle=old.change({'x':.6,'logoId':List.filled(64,'a').join(),'opacity':.4});
    expect(newStyle.x,.6);expect(old.x,0);expect(old.logoId,'');
    expect(StampLayout.decode(newStyle.encode()).values,newStyle.values);
  });
  test('bad settings are sanitized',(){
    final style=StampLayout.decode('{"x":-1,"badgeY":8,"logoScale":99,"mapScale":0,"color":20,"logoId":"../bad"}');
    expect(style.x,0);expect(style.badgeY,1);expect(style.logoScale,1.5);expect(style.mapScale,.5);expect(style.color,0);expect(style.logoId,'');
    expect(StampLayout.decode('invalid').values,StampLayout.defaults.values);
  });
}
