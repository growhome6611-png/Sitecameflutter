/// Capture-time settings shared by the preview and native photo journal.
class StampStyle {
  static const all = 127, logo = 1, project = 2, location = 4,
      supervisor = 8, time = 16, count = 32, map = 64;
  static const languages = {'vi': 'Tiếng Việt', 'zh': '中文', 'en': 'English', 'ja': '日本語', 'ko': '한국어'};
  static const fields = {logo: 'Logo công ty', project: 'Tên công trình',
    location: 'Khu vực thi công', supervisor: 'Người giám sát',
    time: 'Thời gian chụp', count: 'Số thứ tự ảnh', map: 'Mặt bằng định vị'};
  static int safeMask(int value) => value >= 0 && value <= all ? value : all;
  static int safeScale(int value) => value.clamp(70, 120).toInt();
  static String safeLanguage(String value) => languages.containsKey(value) ? value : 'vi';
  static bool has(int mask, int bit) => (mask & bit) != 0;
  static List<String> labels(String lang) => switch (safeLanguage(lang)) {
    'zh' => ['工程项目', '施工区域', '监督人员', '拍摄时间'],
    'en' => ['PROJECT', 'Work area', 'Supervisor', 'Capture time'],
    'ja' => ['工事名', '施工区域', '監督者', '撮影日時'],
    'ko' => ['현장명', '시공 구역', '감독자', '촬영 시간'],
    _ => ['CÔNG TRÌNH', 'Khu vực thi công', 'Người giám sát', 'Thời gian chụp'],
  };
}
