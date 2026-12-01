/// 随笔附件的 `urlType` 推断（后端使用大写 IMAGE/VIDEO/TEXT/OTHER）。
String mediaKindOf(String nameOrUrl, {String? mimeType}) {
  final mime = (mimeType ?? '').toLowerCase();
  if (mime.startsWith('image/')) return 'IMAGE';
  if (mime.startsWith('video/')) return 'VIDEO';
  if (mime.startsWith('text/')) return 'TEXT';

  final path = nameOrUrl.split('?').first.toLowerCase();
  final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')) : '';
  const images = <String>{
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.bmp',
    '.avif',
    '.svg',
  };
  const videos = <String>{'.mp4', '.m4v', '.mov', '.webm', '.mkv', '.avi'};
  const texts = <String>{'.txt', '.md', '.markdown', '.json', '.csv', '.log'};
  if (images.contains(ext)) return 'IMAGE';
  if (videos.contains(ext)) return 'VIDEO';
  if (texts.contains(ext)) return 'TEXT';
  return 'OTHER';
}
