import 'dart:convert';

// Pure helpers for the existing immutable SCF sync format. No network or Flutter dependency.
class RemoteFiles {
  RemoteFiles(Iterable<Map<String,dynamic>> files) { for(final f in files) { add(f); } }
  final _byName=<String,List<Map<String,dynamic>>>{};
  final _byUnit=<String,List<Map<String,dynamic>>>{};
  final verified=<String>{};
  static final _revisionName=RegExp(r'^SCF_rev_(field|[a-f0-9-]{36})_');
  void add(Map<String,dynamic> file) {
    final name=file['name']?.toString()??'';
    (_byName[name]??=[]).add(file);
    final revision=_revisionName.firstMatch(name);
    if(revision!=null) (_byUnit[revision.group(1)!]??=[]).add(file);
  }
  List<Map<String,dynamic>> named(String name)=>_byName[name]??const [];
  List<Map<String,dynamic>> revisions(String unit)=>_byUnit[unit]??const [];
  Iterable<String> get units=>_byUnit.keys;
}

/// Cache only verified manifest bodies, not stale file IDs or listing results.
class RevisionCache {
  RevisionCache({this.maxBytes=8*1024*1024,this.maxEntries=64});
  final int maxBytes,maxEntries;
  final _entries=<String,({int size,Map<String,dynamic> data})>{};
  int _bytes=0;
  int get count=>_entries.length;
  Map<String,dynamic>? lookup(String expectedHash,Map<String,dynamic> liveFile) {
    // Never trust file name or modification timestamp alone.
    if(liveFile['sha256Checksum']!=expectedHash)return null;
    final entry=_entries[expectedHash];
    if(entry==null||int.tryParse('${liveFile['size']}')!=entry.size)return null;
    _entries.remove(expectedHash);_entries[expectedHash]=entry;
    return _copy(entry.data);
  }
  void put(String hash,int size,Map<String,dynamic> verifiedBody) {
    if(size<=0||size>maxBytes)return;
    final old=_entries.remove(hash);if(old!=null)_bytes-=old.size;
    _entries[hash]=(size:size,data:_copy(verifiedBody));_bytes+=size;
    while(_bytes>maxBytes||_entries.length>maxEntries){final first=_entries.keys.first;_bytes-=_entries.remove(first)!.size;}
  }
  Map<String,dynamic> _copy(Map<String,dynamic> body)=>Map<String,dynamic>.from(jsonDecode(jsonEncode(body)) as Map);
  void clear(){_entries.clear();_bytes=0;}
}

bool sameAsset(Map<String,dynamic>? a,Map<String,dynamic> b)=>a!=null&&a['sha']==b['sha']&&a['size']==b['size'];

class SyncMetrics {
  int requests=0,uploaded=0,downloaded=0,uploadBytes=0,downloadBytes=0,manifestHits=0,localHits=0;
  String get summary=>'Drive: $requests yêu cầu · tải lên $uploaded / tải xuống $downloaded file · ${(uploadBytes/1048576).toStringAsFixed(2)} / ${(downloadBytes/1048576).toStringAsFixed(2)} MiB · $manifestHits bản kê cache · $localHits file nội bộ dùng lại';
}
