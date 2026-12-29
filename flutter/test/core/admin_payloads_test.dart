import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/blog.dart';
import 'package:hanphone_blog/data/model/doc.dart';
import 'package:hanphone_blog/data/model/essay.dart';
import 'package:hanphone_blog/data/model/friend_link.dart';
import 'package:hanphone_blog/data/model/person_info.dart';
import 'package:hanphone_blog/data/model/project.dart';
import 'package:hanphone_blog/data/model/user.dart';
import 'package:hanphone_blog/data/repo/admin_payloads.dart';

void main() {
  const type = BlogType(id: 2, name: 'Flutter');
  const tag = Tag(id: 3, name: 'Dart');

  test('博客 payload 回传全部 boolean、tags，并支持清空封面/简介', () {
    const blog = Blog(
      id: 9,
      title: '标题',
      content: '正文',
      description: null,
      firstPicture: null,
      flag: '转载',
      commentabled: false,
      published: true,
      recommend: true,
      shareStatement: true,
      type: type,
      tags: <Tag>[tag],
      user: User(id: 1),
    );
    final payload = blogPayload(blog);
    expect(payload['id'], 9);
    expect(payload['description'], '');
    expect(payload['firstPicture'], '');
    expect(payload['flag'], '转载');
    expect(payload['commentabled'], false);
    expect(payload['shareStatement'], true);
    expect(payload['published'], true);
    expect(payload['recommend'], true);
    expect(payload['type'], <String, Object?>{'id': 2});
    expect(payload['tags'], <Map<String, Object?>>[
      <String, Object?>{'id': 3},
    ]);
    expect((payload['user'] as Map<String, Object?>)['id'], 1);
  });

  test('博客新建不带 id', () {
    const blog = Blog(id: 0, title: 't', content: 'c', type: type);
    expect(blogPayload(blog, includeId: false).containsKey('id'), isFalse);
  });

  test('随笔 payload 不包含 published/recommend，附件字段完整', () {
    final payload = essayPayload(
      title: '随笔',
      content: '正文',
      userId: 7,
      files: const <EssayFileUrl>[
        EssayFileUrl(
          url: 'https://file.hanphone.cn/a.jpg',
          urlType: 'IMAGE',
          width: 800,
          height: 600,
          thumbPath: 'https://file.hanphone.cn/a.thumb.webp',
        ),
      ],
    );
    expect(payload.containsKey('published'), isFalse);
    expect(payload.containsKey('recommend'), isFalse);
    expect(payload['user_id'], 7);
    expect((payload['essayFileUrls'] as List).first, <String, Object?>{
      'url': 'https://file.hanphone.cn/a.jpg',
      'urlType': 'IMAGE',
      'width': 800,
      'height': 600,
      'thumbPath': 'https://file.hanphone.cn/a.thumb.webp',
    });
  });

  test('友链同时回传 url/linkUrl，且不回传 applyText', () {
    const link = FriendLink(
      id: 5,
      name: '友链',
      url: 'https://a.com',
      linkUrl: null,
      description: '简介',
      published: true,
      applyText: '申请原文',
      recommend: true,
    );
    final payload = friendLinkPayload(link);
    expect(payload['url'], 'https://a.com');
    expect(payload['linkUrl'], 'https://a.com');
    expect(payload.containsKey('applyText'), isFalse);
    expect(payload['avatar'], '');
    expect(payload['published'], true);

    const newLink = FriendLink(id: 0, name: '新友链', url: 'https://b.com');
    expect(
      friendLinkPayload(newLink).containsKey('id'),
      isFalse,
      reason: '新建友链不能带 id=0，否则后端会走更新分支',
    );
  });

  test('项目图片字段是 pic_url', () {
    const project = Project(
      id: 4,
      title: '项目',
      picUrl: null,
      url: null,
      type: 3,
      published: true,
    );
    final payload = projectPayload(project);
    expect(payload['pic_url'], '');
    expect(payload['url'], '');
    expect(payload['type'], 3);
    expect(payload['published'], true);

    const newProject = Project(id: 0, title: '新项目');
    expect(
      projectPayload(newProject).containsKey('id'),
      isFalse,
      reason: '新建项目不能带 id=0',
    );
  });

  test('PersonInfo 可选字段传空串，rank 默认 0', () {
    const item = PersonInfo(id: 8, category: 'work', name: '作品');
    final payload = personInfoPayload(item);
    expect(payload['id'], 8);
    expect(payload['description'], '');
    expect(payload['pic_url'], '');
    expect(payload['url'], '');
    expect(payload['icon_src'], '');
    expect(payload['rank'], 0);
  });

  test('文库更新带 id，新增不带 id；docId 保留', () {
    const doc = Doc(
      id: 12,
      docId: 'doc-1-abc',
      title: '文档',
      filename: 'a.pdf',
      fileType: 'PDF',
      docNamespace: 'blog/docs',
      published: true,
    );
    final payload = docPayload(doc);
    expect(payload['id'], 12);
    expect(payload['docId'], 'doc-1-abc');
    expect(payload['docNamespace'], 'blog/docs');
    expect(payload['published'], true);

    const newDoc = Doc(docId: 'doc-2-def', filename: 'b.md');
    expect(docPayload(newDoc).containsKey('id'), isFalse);
  });

  test('摘要配置 enabled 以字符串提交，空 apiKey 不传', () {
    final payload = summarySettingsPayload(
      baseUrl: ' https://api.test/v1 ',
      model: ' model ',
      headers: ' x: y ',
      apiKey: ' ',
      enabled: false,
    );
    expect(payload['baseUrl'], 'https://api.test/v1');
    expect(payload['model'], 'model');
    expect(payload['headers'], 'x: y');
    expect(payload['enabled'], 'false');
    expect(payload.containsKey('apiKey'), isFalse);
  });
}
