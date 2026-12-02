import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/blog.dart';
import '../../../ui/components/remote_image.dart';

/// 文章卡片：与原生 `ArticleCard` 一致 —— 封面 16:9 顶置，正文 16dp 内边距，
/// 底部分类胶囊 + 点赞数 + 日期。
class ArticleCard extends StatelessWidget {
  const ArticleCard({super.key, required this.blog});

  final Blog blog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final description = blog.description;
    final typeName = blog.type?.name;
    final cover = blog.coverUrl;

    return Card(
      child: InkWell(
        onTap: () => context.push('/blog/${blog.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (cover.isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: RemoteImage(url: cover, borderRadius: 0),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    blog.title.isEmpty ? context.tr('无标题') : blog.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (description != null &&
                      description.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      if (typeName != null && typeName.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            typeName,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      const Spacer(),
                      Icon(Icons.favorite, size: 13, color: scheme.outline),
                      const SizedBox(width: 3),
                      Text(
                        '${blog.likes}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        formatDate(blog.createTime),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
