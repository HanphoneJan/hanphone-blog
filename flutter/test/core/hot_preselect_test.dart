import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/hot.dart';
import 'package:hanphone_blog/features/hot/hot_providers.dart';

ModelBenchmarkRow row(String key, String vendor, int rank) {
  return ModelBenchmarkRow(
    modelKey: key,
    displayName: key,
    vendor: vendor,
    rank: rank,
  );
}

void main() {
  test('各代表厂商取排名最高，最多 6 个', () {
    final rows = <ModelBenchmarkRow>[
      row('ds-2', 'DeepSeek', 5),
      row('ds-1', 'DeepSeek', 1),
      row('zai', 'Z.ai', 3),
      row('kimi', 'Kimi', 2),
      row('claude', 'Anthropic', 4),
      row('gpt', 'OpenAI', 6),
      row('gemini', 'Google', 7),
      row('other', 'Meta', 8),
      row('dup', 'OpenAI', 9),
    ];
    final picks = representativeModels(rows);
    expect(picks, hasLength(6));
    expect(picks.map((m) => m.modelKey), <String>[
      'ds-1',
      'zai',
      'kimi',
      'claude',
      'gpt',
      'gemini',
    ]);
  });

  test('缺失厂商跳过，无排名按最后处理', () {
    final rows = <ModelBenchmarkRow>[
      const ModelBenchmarkRow(modelKey: 'a', vendor: 'DeepSeek'),
      row('b', 'DeepSeek', 1),
      const ModelBenchmarkRow(modelKey: 'c', vendor: 'Anthropic'),
    ];
    final picks = representativeModels(rows);
    expect(picks.map((m) => m.modelKey), <String>['b', 'c']);
  });
}
