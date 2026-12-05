/// The drawing's visible pin label is independent of the free-camera counter.
/// IDs, not these labels, identify individual photographs.
class CaptureNumber {
  const CaptureNumber(this.label, this.count, this.sequence);
  final String label;
  final int count, sequence;
  static CaptureNumber next(int previous, {String? pinCode}) {
    final code=pinCode?.trim()??'';
    if(code.isEmpty)return CaptureNumber('${previous+1}',previous+1,previous+1);
    final n=int.tryParse(code);
    return CaptureNumber(code,n!=null&&n>0&&n<=2147483647?n:previous,previous);
  }
}
