import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repo/community_repository.dart';
import 'friend_links_screen.dart';

class ApplyFriendLinkScreen extends ConsumerStatefulWidget {
  const ApplyFriendLinkScreen({super.key});

  @override
  ConsumerState<ApplyFriendLinkScreen> createState() =>
      _ApplyFriendLinkScreenState();
}

class _ApplyFriendLinkScreenState
    extends ConsumerState<ApplyFriendLinkScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _url = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _avatar = TextEditingController();
  final TextEditingController _applyText = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _description.dispose();
    _avatar.dispose();
    _applyText.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final applyText = _applyText.text.trim();
    final name = _name.text.trim();
    final url = _url.text.trim();
    if (applyText.isEmpty) {
      if (name.isEmpty || url.isEmpty) {
        setState(() => _error = '请填写站点名称与网址，或直接粘贴申请文本');
        return;
      }
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        setState(() => _error = '网址需要以 http:// 或 https:// 开头');
        return;
      }
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(communityRepositoryProvider).applyFriendLink(
            name: name,
            url: url,
            description: _description.text.trim(),
            avatar: _avatar.text.trim().isEmpty ? null : _avatar.text.trim(),
            applyText: applyText.isEmpty ? null : applyText,
          );
      if (!mounted) return;
      ref.invalidate(friendLinksProvider);
      context.pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('申请已提交，等待管理员审核')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('申请友链')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '填写站点信息，或直接粘贴对方已有的申请文本（二选一）。提交后需要管理员审核才会展示。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: '站点名称',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: '站点网址（http/https）',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: '一句话介绍',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _avatar,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: '头像 / 站点图标 URL（可选）',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _applyText,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: '或粘贴申请文本（填写后优先使用）',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('提交申请'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
