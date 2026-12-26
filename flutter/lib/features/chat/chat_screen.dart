import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/jwt.dart';
import '../../core/i18n/l10n.dart';
import '../../core/net/api_exception.dart';
import '../../core/platform/doc_file_actions.dart';
import '../../core/utils/format.dart';
import '../../data/chat/chat_socket.dart';
import '../../data/model/call.dart';
import '../../data/model/chat.dart';
import '../../data/repo/chat_file_repository.dart';
import '../call/call_controller.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/user_widgets.dart';
import 'chat_picker.dart';

/// 与博主（管理员）单聊时对端的固定 id。
const int _adminUserId = 1000;

/// 博主昵称（展示文案，跟随语言）。
String get _adminPeerName => L10n.tr('寒枫（博主）');

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

sealed class _ChatTarget {
  const _ChatTarget();
}

class _PublicTarget extends _ChatTarget {
  const _PublicTarget();
}

class _AdminTarget extends _ChatTarget {
  const _AdminTarget();
}

class _UserTarget extends _ChatTarget {
  const _UserTarget(this.user);

  final ChatUser user;
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final socket = ref.read(chatSocketProvider);
    socket.notice.addListener(_onNotice);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    socket.setAppResumed(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ref.read(chatSocketProvider).notice.removeListener(_onNotice);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref
        .read(chatSocketProvider)
        .setAppResumed(state == AppLifecycleState.resumed);
  }

  void _onNotice() {
    final text = ref.read(chatSocketProvider).notice.value;
    if (text == null || text.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    ref.read(chatSocketProvider).notice.value = null;
  }

  void _openConversation(_ChatTarget target) {
    switch (target) {
      case _PublicTarget():
        context.push('/chat/public');
      case _AdminTarget():
        context.push('/chat/$_adminUserId');
      case _UserTarget(:final user):
        context.push('/chat/${user.id}', extra: user);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider)?.user;
    if (user == null) {
      return const SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: <Widget>[
            _ChatPageTitle(),
            Expanded(child: _LoginGate(message: '登录后可查看消息')),
          ],
        ),
      );
    }

    return SafeArea(
      top: true,
      bottom: false,
      child: Column(
        children: <Widget>[
          const _ChatPageTitle(),
          Expanded(child: _ConversationListView(onOpen: _openConversation)),
        ],
      ),
    );
  }
}

class _ChatPageTitle extends StatelessWidget {
  const _ChatPageTitle();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              context.tr('消息'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Divider(
          height: 1,
          thickness: 1.5 / MediaQuery.devicePixelRatioOf(context),
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ],
    );
  }
}

// ==================== 登录门禁 ====================

class _LoginGate extends StatelessWidget {
  const _LoginGate({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              context.tr(message),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.push('/login'),
              child: Text(context.tr('去登录')),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== 公共聊天室 ====================

class _PublicChatView extends ConsumerStatefulWidget {
  const _PublicChatView({this.onBack});

  final VoidCallback? onBack;

  @override
  ConsumerState<_PublicChatView> createState() => _PublicChatViewState();
}

class _PublicChatViewState extends ConsumerState<_PublicChatView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  int _lastMessageCount = 0;
  bool _initialScrollDone = false;

  @override
  void initState() {
    super.initState();
    final socket = ref.read(chatSocketProvider);
    socket.publicMessages.addListener(_onMessages);
    // 进入公共聊天室即视为已读；离开后新消息重新计入未读角标
    socket.setPublicRoomViewing(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
      _initialScrollDone = true;
      _lastMessageCount = socket.publicMessages.value.length;
    });
  }

  @override
  void dispose() {
    final socket = ref.read(chatSocketProvider);
    socket.publicMessages.removeListener(_onMessages);
    socket.setPublicRoomViewing(false);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onMessages() {
    final messages = ref.read(chatSocketProvider).publicMessages.value;
    final length = messages.length;
    if (length == _lastMessageCount) return;
    final grew = length > _lastMessageCount;
    _lastMessageCount = length;
    if (!grew || messages.isEmpty) return;
    final nearBottom =
        _scroll.hasClients &&
        (_scroll.position.maxScrollExtent - _scroll.position.pixels <= 180);
    final lastMine = messages.last.isMine(
      ref.read(authControllerProvider)?.user?.id,
    );
    if (!_initialScrollDone || nearBottom || lastMine) {
      _initialScrollDone = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (!ref.read(chatSocketProvider).sendPublic(text)) return;
    _controller.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final socket = ref.watch(chatSocketProvider);
    final user = ref.watch(authControllerProvider)?.user;
    final myId = user?.id;
    final myAvatar = user?.avatar;

    if (user == null) {
      return const _LoginGate(message: '登录后可进入聊天室');
    }

    return Column(
      children: <Widget>[
        _PublicChatHeader(onBack: widget.onBack),
        Expanded(
          child: ValueListenableBuilder<List<PublicChatMessage>>(
            valueListenable: socket.publicMessages,
            builder: (context, messages, child) {
              if (messages.isEmpty) {
                return const SizedBox.expand();
              }
              final items = buildChatItems(<ChatMsgLike>[
                for (final message in messages)
                  ChatMsgLike(
                    key: message.clientTempId ??
                        message.tempId ??
                        'id_${message.id}',
                    content: message.content,
                    senderId: message.userId ?? 0,
                    fromAi: message.fromAi,
                    nickname: message.nickname,
                    avatar: message.avatar,
                    timestamp: message.timestamp,
                    mine: message.isMine(myId),
                    // 仅流式 AI 气泡自成一组，避免与终态消息粘连。
                    forceGroupStart:
                        message.tempId != null && message.fromAi,
                    clientTempId: message.clientTempId,
                    sendState: message.sendState,
                  ),
              ]);
              return ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) => KeyedSubtree(
                  key: ValueKey<String>(items[index].key),
                  child: _ChatItemView(
                    item: items[index],
                    myAvatar: myAvatar,
                    onRetry: socket.retryPublic,
                  ),
                ),
              );
            },
          ),
        ),
        _ChatComposer(
          controller: _controller,
          hint: context.tr('说点什么…（@寒枫 召唤 AI）'),
          onSend: _send,
          bottomSafe: true,
        ),
      ],
    );
  }
}

class _PublicChatHeader extends ConsumerWidget {
  const _PublicChatHeader({this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final socket = ref.watch(chatSocketProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(
        children: <Widget>[
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              tooltip: context.tr('返回'),
              icon: const Icon(Icons.arrow_back_outlined),
            ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.groups_outlined,
              size: 20,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr('公共聊天室'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: socket.onlineCount,
            builder: (context, count, child) => Text(
              context.tr('在线 {count} 人', {'count': count}),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== 私信 ====================

class _PrivateConversationView extends ConsumerStatefulWidget {
  const _PrivateConversationView({
    required this.peer,
    this.peerName,
    this.peerAvatar,
    this.onBack,
  });

  final int peer;
  final String? peerName;
  final String? peerAvatar;
  final VoidCallback? onBack;

  @override
  ConsumerState<_PrivateConversationView> createState() =>
      _PrivateConversationViewState();
}

class _PrivateConversationViewState
    extends ConsumerState<_PrivateConversationView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// 已发起加载的会话对端，避免每帧重复拉取（登录后回到本页也能补一次）。
  int? _openedPeer;
  bool _uploadingFile = false;
  double? _uploadProgress;
  int _lastMessageCount = 0;
  bool _initialScrollDone = false;

  @override
  void initState() {
    super.initState();
    final socket = ref.read(chatSocketProvider);
    socket.privateMessages.addListener(_onMessages);
    _openIfNeeded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
      _initialScrollDone = true;
    });
  }

  void _openIfNeeded() {
    if (!mounted) return;
    if (ref.read(authControllerProvider)?.user == null) return;
    if (_openedPeer == widget.peer) return;
    _openedPeer = widget.peer;
    unawaited(ref.read(chatSocketProvider).openConversation(widget.peer));
  }

  @override
  void dispose() {
    final socket = ref.read(chatSocketProvider);
    socket.privateMessages.removeListener(_onMessages);
    socket.closeConversation(widget.peer);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onMessages() {
    final messages = ref.read(chatSocketProvider).privateMessages.value;
    final length = messages.length;
    if (length == _lastMessageCount) return; // 已读回执等仅改字段，不滚动
    final grew = length > _lastMessageCount;
    _lastMessageCount = length;
    if (!grew || messages.isEmpty) return;
    final nearBottom =
        _scroll.hasClients &&
        (_scroll.position.maxScrollExtent - _scroll.position.pixels <= 180);
    final lastMine = messages.last.isMine(
      ref.read(authControllerProvider)?.user?.id,
    );
    if (!_initialScrollDone || nearBottom || lastMine) {
      _initialScrollDone = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (!ref.read(chatSocketProvider).sendPrivate(text)) return;
    _controller.clear();
    FocusScope.of(context).unfocus();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorText(Object error) {
    if (error is ApiException) return context.tr(error.message);
    final raw = error.toString();
    final text = raw.startsWith('Exception: ') ? raw.substring(11) : raw;
    return context.tr(text);
  }

  Future<void> _openAttachSheet() async {
    if (_uploadingFile) return;
    await showAttachmentSourceSheet(
      context,
      onGallery: () => unawaited(_pickFromGallery()),
      onCamera: () => unawaited(_capturePhoto()),
      onFile: () => unawaited(_pickFromFiles()),
    );
  }

  Future<void> _pickFromGallery() async {
    if (!mounted || _uploadingFile) return;
    if (!Platform.isAndroid) {
      await _pickImageViaSelector();
      return;
    }
    var status = await Permission.photos.status;
    if (!status.isGranted) {
      status = await Permission.photos.request();
    }
    if (!mounted) return;
    if (!status.isGranted) {
      final uri = await ChatMediaChannel.pickSystemImage();
      if (!mounted || uri == null) return;
      await _sendPickedUri(uri);
      return;
    }
    final result = await Navigator.of(context).push<GalleryPick>(
      MaterialPageRoute<GalleryPick>(
        builder: (_) => const ChatGalleryPage(),
        fullscreenDialog: true,
      ),
    );
    if (!mounted || result == null) return;
    if (result.fallback) {
      final uri = await ChatMediaChannel.pickSystemImage();
      if (!mounted || uri == null) return;
      await _sendPickedUri(uri);
      return;
    }
    final image = result.image;
    if (image == null) return;
    await _sendPickedUri(image.uri, name: image.name);
  }

  Future<void> _pickImageViaSelector() async {
    XFile? file;
    try {
      file = await openFile(
        acceptedTypeGroups: const <XTypeGroup>[
          XTypeGroup(
            label: '图片',
            extensions: <String>[
              'png',
              'jpg',
              'jpeg',
              'gif',
              'webp',
              'bmp',
              'heic',
              'heif',
              'avif',
            ],
          ),
        ],
      );
    } catch (error) {
      if (!mounted) return;
      _showSnack(context.tr('选择文件失败：{error}', {'error': _errorText(error)}));
      return;
    }
    if (!mounted || file == null) return;
    await _sendPickedFile(file);
  }

  Future<void> _capturePhoto() async {
    if (!mounted || _uploadingFile) return;
    if (!Platform.isAndroid) {
      _showSnack(context.tr('当前平台不支持拍照'));
      return;
    }
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
    }
    if (!mounted) return;
    if (!status.isGranted) {
      _showSnack(context.tr('未授予相机权限'));
      return;
    }
    try {
      final file = await ChatMediaChannel.capturePhoto();
      if (!mounted || file == null) return;
      await _sendPickedFile(file);
    } catch (error) {
      if (!mounted) return;
      _showSnack(context.tr('打开相机失败：{error}', {'error': _errorText(error)}));
    }
  }

  Future<void> _pickFromFiles() async {
    if (!mounted || _uploadingFile) return;
    if (!Platform.isAndroid) {
      await _pickFileViaSelector();
      return;
    }
    final result = await Navigator.of(context).push<FilePick>(
      MaterialPageRoute<FilePick>(
        builder: (_) => const ChatFilePickerPage(),
        fullscreenDialog: true,
      ),
    );
    if (!mounted || result == null) return;
    if (result.browseAll) {
      await _pickFileViaSelector();
      return;
    }
    final item = result.file;
    if (item == null) return;
    await _sendPickedUri(item.uri, name: item.name, mime: item.mime);
  }

  Future<void> _pickFileViaSelector() async {
    XFile? file;
    try {
      file = await openFile();
    } catch (error) {
      if (!mounted) return;
      _showSnack(context.tr('选择文件失败：{error}', {'error': _errorText(error)}));
      return;
    }
    if (!mounted || file == null) return;
    await _sendPickedFile(file);
  }

  Future<void> _sendPickedUri(String uri, {String? name, String? mime}) async {
    if (!mounted || _uploadingFile) return;
    XFile? file;
    try {
      file = await ChatMediaChannel.copyUri(uri, name: name, mime: mime);
    } catch (error) {
      if (!mounted) return;
      _showSnack(context.tr('读取文件失败：{error}', {'error': _errorText(error)}));
      return;
    }
    if (!mounted || file == null) return;
    await _sendPickedFile(file);
  }

  Future<void> _sendPickedFile(XFile file) async {
    if (!mounted || _uploadingFile) return;
    final isCacheCopy =
        file.path.contains('/chat_picked/') ||
        file.path.contains('/chat_camera/');
    void cleanupCopy() {
      if (!isCacheCopy) return;
      try {
        final copied = File(file.path);
        if (copied.existsSync()) copied.deleteSync();
      } catch (_) {}
    }

    final int length;
    try {
      length = await file.length();
    } catch (error) {
      cleanupCopy();
      if (!mounted) return;
      _showSnack(context.tr('读取文件失败：{error}', {'error': _errorText(error)}));
      return;
    }
    if (!mounted) {
      cleanupCopy();
      return;
    }
    if (length <= 0) {
      cleanupCopy();
      _showSnack(context.tr('不能发送空文件'));
      return;
    }
    if (length > ChatFileRepository.maxFileSize) {
      cleanupCopy();
      _showSnack(context.tr('文件不能超过 20MB'));
      return;
    }

    setState(() {
      _uploadingFile = true;
      _uploadProgress = 0;
    });
    try {
      final repo = ref.read(chatFileRepositoryProvider);
      final meta = await repo.uploadPrivateFile(
        file,
        onSendProgress: (sent, total) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = total > 0 ? (sent / total).clamp(0.0, 1.0) : null;
          });
        },
      );
      // 上传后若期间 token 临近过期，先刷新再发 socket 消息。
      await repo.ensureFreshToken();
      if (!mounted) return;
      final socket = ref.read(chatSocketProvider);
      if (!await socket.waitForConnected()) {
        if (!mounted) return;
        _showSnack(context.tr('聊天服务未连接，请稍后再试'));
        return;
      }
      socket.sendPrivateFile(meta);
    } catch (error) {
      if (!mounted) return;
      _showSnack(context.tr('上传失败：{error}', {'error': _errorText(error)}));
    } finally {
      cleanupCopy();
      if (mounted) {
        setState(() {
          _uploadingFile = false;
          _uploadProgress = null;
        });
      }
    }
  }

  void _retry() {
    unawaited(
      ref.read(chatSocketProvider).openConversation(widget.peer, force: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final socket = ref.watch(chatSocketProvider);
    final user = ref.watch(authControllerProvider)?.user;
    final callController = ref.watch(callControllerProvider);

    if (user == null) {
      _openedPeer = null;
      return const _LoginGate(message: '登录后可给博主发私信');
    }
    if (_openedPeer != widget.peer) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openIfNeeded());
    }

    return ValueListenableBuilder<List<ChatUser>>(
      valueListenable: socket.users,
      builder: (context, users, child) {
        return ValueListenableBuilder<ChatUser?>(
          valueListenable: socket.adminProfile,
          builder: (context, admin, child) {
            final selfChat = user.id == widget.peer;
            final adminPeer = !user.isAdmin && widget.peer == _adminUserId;
            final peerUser = adminPeer
                ? null
                : _findChatUser(users, widget.peer);
            final peerName = adminPeer
                ? _adminPeerName
                : (peerUser?.displayName ??
                      widget.peerName ??
                      context.tr('私信'));
            // 对端头像：普通用户看博主取 adminProfile，其余取用户表 / 路由参数。
            final peerAvatar = adminPeer
                ? admin?.avatar
                : (peerUser?.avatar ?? widget.peerAvatar);

            final callPeer = CallPeer(
              id: widget.peer,
              nickname: peerName,
              avatar: peerAvatar,
            );

            return Column(
              children: <Widget>[
                _PrivateHeader(
                  peerName: peerName,
                  peerAvatar: peerAvatar,
                  onBack: widget.onBack,
                  callSupported: callController.supported && !selfChat,
                  onVoiceCall: () => unawaited(
                    callController.startCall(callPeer, CallMedia.audio),
                  ),
                  onVideoCall: () => unawaited(
                    callController.startCall(callPeer, CallMedia.video),
                  ),
                ),
                Expanded(
                  child: ValueListenableBuilder<List<PrivateChatMessage>>(
                    valueListenable: socket.privateMessages,
                    builder: (context, messages, child) {
                      if (messages.isEmpty) {
                        return ValueListenableBuilder<String?>(
                          valueListenable: socket.privateError,
                          builder: (context, error, child) {
                            if (error == null) return const SizedBox.expand();
                            return _ChatEmpty(
                              message: error,
                              isError: true,
                              onRetry: _retry,
                            );
                          },
                        );
                      }
                      final items = buildChatItems(<ChatMsgLike>[
                        for (final message in messages)
                          _privateMsgLike(
                            message,
                            myId: user.id,
                            peerName: peerName,
                            peerAvatar: peerAvatar,
                          ),
                      ]);
                      return ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) => KeyedSubtree(
                          key: ValueKey<String>(items[index].key),
                          child: _ChatItemView(
                            item: items[index],
                            myAvatar: user.avatar,
                            onRetry: socket.retryPrivate,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                _ChatComposer(
                  controller: _controller,
                  hint: adminPeer
                      ? context.tr('给博主留言…')
                      : selfChat
                      ? context.tr('给自己留言…')
                      : context.tr('回复 {name}…', {'name': peerName}),
                  onSend: _send,
                  bottomSafe: true,
                  onPickFile: _openAttachSheet,
                  uploading: _uploadingFile,
                  uploadProgress: _uploadProgress,
                ),
              ],
            );
          },
        );
      },
    );
  }
}

ChatMsgLike _privateMsgLike(
  PrivateChatMessage message, {
  required int? myId,
  required String peerName,
  required String? peerAvatar,
}) {
  final mine = message.isMine(myId);
  return ChatMsgLike(
    key: message.clientTempId != null
        ? 'p_${message.clientTempId}'
        : 'p_${message.id}_${message.timestamp}',
    content: message.content,
    senderId: message.senderId,
    fromAi: message.fromAi,
    nickname: message.fromAi ? 'AI' : (mine ? L10n.tr('我') : peerName),
    avatar: (message.fromAi || mine) ? null : peerAvatar,
    timestamp: message.timestamp,
    mine: mine,
    showRead: mine && message.isRead && message.id > 0 && !message.isCallRecord,
    kind: message.kind,
    callMedia: message.meta?.media,
    fileMeta: message.isFileRecord ? message.fileMeta : null,
    clientTempId: message.clientTempId,
    sendState: message.sendState,
  );
}

class _PrivateHeader extends StatelessWidget {
  const _PrivateHeader({
    required this.peerName,
    this.peerAvatar,
    this.onBack,
    this.callSupported = false,
    this.onVoiceCall,
    this.onVideoCall,
  });

  final String peerName;
  final String? peerAvatar;
  final VoidCallback? onBack;
  final bool callSupported;
  final VoidCallback? onVoiceCall;
  final VoidCallback? onVideoCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(
        children: <Widget>[
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              tooltip: context.tr('返回'),
              icon: const Icon(Icons.arrow_back_outlined),
            ),
          Avatar(url: peerAvatar, name: peerName, size: 34),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              peerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (callSupported)
            IconButton(
              onPressed: () => _showCallOptions(context),
              tooltip: context.tr('通话'),
              icon: Icon(Icons.call_outlined, color: scheme.primary),
            ),
        ],
      ),
    );
  }

  void _showCallOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _CallOptionTile(
              icon: Icons.call_outlined,
              label: context.tr('语音通话'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                onVoiceCall?.call();
              },
            ),
            const _ConversationDivider(),
            _CallOptionTile(
              icon: Icons.videocam_outlined,
              label: context.tr('视频通话'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                onVideoCall?.call();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _CallOptionTile extends StatelessWidget {
  const _CallOptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 22, color: scheme.primary),
            const SizedBox(width: 14),
            Text(label, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

// ==================== 会话列表 ====================

class _ConversationListView extends ConsumerWidget {
  const _ConversationListView({required this.onOpen});

  final ValueChanged<_ChatTarget> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider)?.user;
    final socket = ref.watch(chatSocketProvider);
    if (user == null) {
      return const _LoginGate(message: '登录后可查看消息');
    }
    return ValueListenableBuilder<Map<int, int>>(
      valueListenable: socket.unreadByUser,
      builder: (context, unread, child) {
        return ValueListenableBuilder<int>(
          valueListenable: socket.publicUnread,
          builder: (context, publicUnread, child) {
            final publicTile = _PublicRoomTile(
              unread: publicUnread,
              onTap: () => onOpen(const _PublicTarget()),
            );
            if (!user.isAdmin) {
              return ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: <Widget>[
                  publicTile,
                  const _ConversationDivider(),
                  ValueListenableBuilder<ChatUser?>(
                    valueListenable: socket.adminProfile,
                    builder: (context, admin, child) => _ConversationTile(
                      title: _adminPeerName,
                      subtitle: _presenceLabel(context, admin),
                      subtitleHighlighted: admin?.isOnline ?? false,
                      avatarUrl: admin?.avatar,
                      avatarName: _adminPeerName,
                      online: admin?.isOnline ?? false,
                      unread: unread[_adminUserId] ?? 0,
                      onTap: () => onOpen(const _AdminTarget()),
                    ),
                  ),
                ],
              );
            }
            return ValueListenableBuilder<List<ChatUser>>(
              valueListenable: socket.users,
              builder: (context, users, child) {
                return ValueListenableBuilder<bool>(
                  valueListenable: socket.usersLoading,
                  builder: (context, loading, child) {
                    final empty = users.isEmpty;
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 6),
                      itemCount: 1 + (empty ? 1 : users.length),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Column(
                            children: <Widget>[
                              publicTile,
                              const _ConversationDivider(),
                            ],
                          );
                        }
                        if (empty) {
                          if (loading) return const _InboxSkeleton();
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: _ChatEmpty(message: '还没有用户发来私信'),
                          );
                        }
                        final i = index - 1;
                        final item = users[i];
                        return Column(
                          children: <Widget>[
                            _ConversationTile(
                              title: item.displayName,
                              subtitle: _presenceLabel(context, item),
                              subtitleHighlighted: item.isOnline,
                              avatarUrl: item.avatar,
                              avatarName: item.displayName,
                              online: item.isOnline,
                              unread: unread[item.id] ?? 0,
                              onTap: () => onOpen(_UserTarget(item)),
                            ),
                            if (i < users.length - 1)
                              const _ConversationDivider(),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _PublicRoomTile extends ConsumerWidget {
  const _PublicRoomTile({required this.unread, required this.onTap});

  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final socket = ref.watch(chatSocketProvider);
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: socket.onlineCount,
      builder: (context, count, child) => _ConversationTile(
        title: context.tr('公共聊天室'),
        subtitle: context.tr('在线 {count} 人', {'count': count}),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.groups_outlined,
            size: 24,
            color: scheme.onPrimaryContainer,
          ),
        ),
        unread: unread,
        onTap: onTap,
      ),
    );
  }
}

class _ConversationDivider extends StatelessWidget {
  const _ConversationDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1.5 / MediaQuery.devicePixelRatioOf(context),
      color: Theme.of(context).colorScheme.outlineVariant
          .withValues(alpha: 0.6),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.title,
    required this.subtitle,
    required this.unread,
    required this.onTap,
    this.subtitleHighlighted = false,
    this.avatarUrl,
    this.avatarName,
    this.online = false,
    this.leading,
  });

  final String title;
  final String subtitle;
  final int unread;
  final VoidCallback onTap;
  final bool subtitleHighlighted;
  final String? avatarUrl;
  final String? avatarName;
  final bool online;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final leadingWidget =
        leading ??
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Avatar(url: avatarUrl, name: avatarName ?? title, size: 44),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: online
                      ? const Color(0xFF27AE60)
                      : const Color(0xFFB0B7C3),
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 2),
                ),
              ),
            ),
          ],
        );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: <Widget>[
            SizedBox(width: 44, height: 44, child: leadingWidget),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 21 / 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      height: 17 / 11,
                      color: subtitleHighlighted
                          ? scheme.primary
                          : scheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            if (unread > 0)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimary,
                    fontSize: 10,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _presenceLabel(BuildContext context, ChatUser? user) {
  if (user == null) return context.tr('离线');
  if (user.isOnline) return context.tr('在线');
  final lastSeenAt = user.lastSeenAt;
  if (lastSeenAt != null && lastSeenAt > 0) {
    return context.tr('最后在线 {time}', {'time': _lastSeenText(lastSeenAt)});
  }
  return context.tr('离线');
}

String _lastSeenText(int epochMs) {
  final date = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final diff = DateTime.now().difference(date);
  if (diff.inMinutes < 1) return L10n.tr('刚刚');
  if (diff.inMinutes < 60) {
    return L10n.tr('{n}分钟前', {'n': diff.inMinutes});
  }
  if (diff.inHours < 24) return L10n.tr('{n}小时前', {'n': diff.inHours});
  if (diff.inDays < 7) return L10n.tr('{n}天前', {'n': diff.inDays});
  return L10n.tr('{m}月{d}日', {'m': date.month, 'd': date.day});
}

class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (var index = 0; index < 8; index++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: <Widget>[
                const SkeletonBox(width: 44, height: 44, radius: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FractionallySizedBox(
                        widthFactor: 0.45,
                        alignment: Alignment.centerLeft,
                        child: const SkeletonBox(height: 14, radius: 4),
                      ),
                      const SizedBox(height: 7),
                      FractionallySizedBox(
                        widthFactor: 0.78,
                        alignment: Alignment.centerLeft,
                        child: const SkeletonBox(height: 12, radius: 4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class ChatConversationScreen extends StatelessWidget {
  const ChatConversationScreen({
    super.key,
    required this.userId,
    this.initialUser,
  });

  final int userId;
  final ChatUser? initialUser;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 会话页：白底，气泡才是「浮在纸上」
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        top: true,
        bottom: false,
        child: _PrivateConversationView(
          peer: userId,
          peerName: initialUser?.displayName,
          peerAvatar: initialUser?.avatar,
          onBack: () => context.pop(),
        ),
      ),
    );
  }
}

class ChatPublicConversationScreen extends StatelessWidget {
  const ChatPublicConversationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        top: true,
        bottom: false,
        child: _PublicChatView(onBack: () => context.pop()),
      ),
    );
  }
}

// ==================== 输入栏 ====================

class _ChatComposer extends StatelessWidget {
  const _ChatComposer({
    required this.controller,
    required this.hint,
    required this.onSend,
    required this.bottomSafe,
    this.onPickFile,
    this.uploading = false,
    this.uploadProgress,
  });

  final TextEditingController controller;
  final String hint;
  final Future<void> Function() onSend;
  final bool bottomSafe;
  final VoidCallback? onPickFile;
  final bool uploading;
  final double? uploadProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = bottomSafe ? MediaQuery.paddingOf(context).bottom : 0.0;
    final progress = uploadProgress;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 6, 10, 12 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (uploading)
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 4, bottom: 6),
              child: Row(
                children: <Widget>[
                  Text(
                    context.tr('上传中…'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress?.clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                  if (progress != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Text(
                      '${(progress.clamp(0.0, 1.0) * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 1,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.outline,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: scheme.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              // 输入框为空显示附件按钮，开始输入后切换为发送按钮
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, child) {
                  if (value.text.trim().isNotEmpty) {
                    return IconButton(
                      onPressed: onSend,
                      tooltip: context.tr('发送'),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 40,
                      ),
                      iconSize: 20,
                      icon: Icon(Icons.send_outlined, color: scheme.primary),
                    );
                  }
                  if (onPickFile == null) return const SizedBox.shrink();
                  return IconButton(
                    onPressed: uploading ? null : onPickFile,
                    tooltip: context.tr('发送文件'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    iconSize: 24,
                    icon: Icon(
                      Icons.add_circle_outline,
                      color: uploading
                          ? scheme.outlineVariant
                          : scheme.onSurfaceVariant,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ==================== 空态 / 分隔 / 气泡 ====================

class _ChatEmpty extends StatelessWidget {
  const _ChatEmpty({required this.message, this.isError = false, this.onRetry});

  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              context.tr(message),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isError ? scheme.error : scheme.outline,
              ),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: Text(context.tr('重试'))),
          ],
        ),
      ),
    );
  }
}

/// 聊天列表展示元素：日期/时间分隔、消息。
sealed class ChatItem {
  const ChatItem({required this.key});

  final String key;
}

class ChatDateDivider extends ChatItem {
  const ChatDateDivider({required super.key, required this.text});

  final String text;
}

class ChatTimeDivider extends ChatItem {
  const ChatTimeDivider({required super.key, required this.text});

  final String text;
}

class ChatMessageItem extends ChatItem {
  const ChatMessageItem({
    required super.key,
    required this.content,
    required this.mine,
    required this.fromAi,
    required this.nickname,
    required this.avatar,
    required this.timestamp,
    required this.groupStart,
    required this.groupEnd,
    this.showRead = false,
    this.callRecord = false,
    this.callMedia,
    this.fileMeta,
    this.clientTempId,
    this.sendState = ChatSendState.sent,
  });

  final String content;
  final bool mine;
  final bool fromAi;
  final String nickname;
  final String? avatar;
  final String timestamp;
  final bool groupStart;
  final bool groupEnd;
  final bool showRead;
  final bool callRecord;
  final String? callMedia;
  final FileMessageMeta? fileMeta;
  final String? clientTempId;
  final ChatSendState sendState;

  ChatMessageItem copyWith({bool? groupStart, bool? groupEnd}) {
    return ChatMessageItem(
      key: key,
      content: content,
      mine: mine,
      fromAi: fromAi,
      nickname: nickname,
      avatar: avatar,
      timestamp: timestamp,
      groupStart: groupStart ?? this.groupStart,
      groupEnd: groupEnd ?? this.groupEnd,
      showRead: showRead,
      callRecord: callRecord,
      callMedia: callMedia,
      fileMeta: fileMeta,
      clientTempId: clientTempId,
      sendState: sendState,
    );
  }
}

/// 统一的消息中间态（公共聊天室 / 私信共用）。
class ChatMsgLike {
  const ChatMsgLike({
    required this.key,
    required this.content,
    required this.senderId,
    required this.fromAi,
    required this.nickname,
    required this.avatar,
    required this.timestamp,
    required this.mine,
    this.showRead = false,
    this.forceGroupStart = false,
    this.kind = 'text',
    this.callMedia,
    this.fileMeta,
    this.clientTempId,
    this.sendState = ChatSendState.sent,
  });

  final String key;
  final String content;
  final int senderId;
  final bool fromAi;
  final String nickname;
  final String? avatar;
  final String timestamp;
  final bool mine;
  final bool showRead;
  final bool forceGroupStart;
  final String kind;
  final String? callMedia;
  final FileMessageMeta? fileMeta;
  final String? clientTempId;
  final ChatSendState sendState;

  bool get callRecord => kind == 'call';
}

/// 相邻消息间隔超过该时长 → 拆新组并插入时间分隔。
const Duration _groupGap = Duration(minutes: 5);

/// 连续同发送者 / 同 AI 属性 / 间隔 ≤5 分钟的消息自动成组；
/// 跨天插日期胶囊，同日超 5 分钟插居中时间分隔。
List<ChatItem> buildChatItems(List<ChatMsgLike> messages) {
  final items = <ChatItem>[];
  ChatMsgLike? previous;
  var lastMessageIndex = -1;

  for (final message in messages) {
    final prev = previous;
    var groupStart = prev == null;
    if (prev != null) {
      final time = _parseChatTime(message.timestamp);
      final prevTime = _parseChatTime(prev.timestamp);
      var isNewDay = false;
      var isBigGap = false;
      if (time != null && prevTime != null) {
        isNewDay = !_isSameDay(time, prevTime);
        isBigGap = time.difference(prevTime) > _groupGap;
      }
      final newGroup =
          prev.mine != message.mine ||
          prev.senderId != message.senderId ||
          prev.fromAi != message.fromAi ||
          prev.kind == 'call' ||
          message.kind == 'call' ||
          prev.kind == 'file' ||
          message.kind == 'file' ||
          isBigGap ||
          isNewDay ||
          message.forceGroupStart;

      if (isNewDay && time != null) {
        items.add(
          ChatDateDivider(key: 'date_${message.key}', text: _dateLabel(time)),
        );
      } else if (isBigGap) {
        items.add(
          ChatTimeDivider(key: 'time_${message.key}', text: _clock(message)),
        );
      }
      if (newGroup && lastMessageIndex >= 0) {
        items[lastMessageIndex] = (items[lastMessageIndex] as ChatMessageItem)
            .copyWith(groupEnd: true);
      }
      groupStart = newGroup;
    }
    items.add(
      ChatMessageItem(
        key: 'msg_${message.key}',
        content: message.content,
        mine: message.mine,
        fromAi: message.fromAi,
        nickname: message.nickname,
        avatar: message.avatar,
        timestamp: message.timestamp,
        groupStart: groupStart,
        groupEnd: false,
        showRead: message.showRead,
        callRecord: message.callRecord,
        callMedia: message.callMedia,
        fileMeta: message.fileMeta,
        clientTempId: message.clientTempId,
        sendState: message.sendState,
      ),
    );
    lastMessageIndex = items.length - 1;
    previous = message;
  }

  if (lastMessageIndex >= 0) {
    items[lastMessageIndex] = (items[lastMessageIndex] as ChatMessageItem)
        .copyWith(groupEnd: true);
  }
  return items;
}

class _ChatItemView extends StatelessWidget {
  const _ChatItemView({required this.item, this.myAvatar, this.onRetry});

  final ChatItem item;
  final String? myAvatar;
  final ValueChanged<String>? onRetry;

  @override
  Widget build(BuildContext context) {
    return switch (item) {
      ChatDateDivider(:final text) => _DateDividerChip(text: text),
      ChatTimeDivider(:final text) => _TimeDividerLabel(text: text),
      ChatMessageItem(
        :final content,
        :final mine,
        :final fromAi,
        :final nickname,
        :final avatar,
        :final timestamp,
        :final groupStart,
        :final groupEnd,
        :final showRead,
        :final callRecord,
        :final callMedia,
        :final fileMeta,
        :final clientTempId,
        :final sendState,
      ) =>
        _MessageBubble(
          content: content,
          mine: mine,
          fromAi: fromAi,
          nickname: nickname,
          avatar: avatar,
          timestamp: timestamp,
          myAvatar: myAvatar,
          showRead: showRead,
          groupStart: groupStart,
          groupEnd: groupEnd,
          callRecord: callRecord,
          callMedia: callMedia,
          fileMeta: fileMeta,
          sendState: sendState,
          onRetry: sendState == ChatSendState.failed &&
                  clientTempId != null &&
                  onRetry != null
              ? () => onRetry!(clientTempId)
              : null,
        ),
    };
  }
}

class _DateDividerChip extends StatelessWidget {
  const _DateDividerChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeDividerLabel extends StatelessWidget {
  const _TimeDividerLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}

/// 聊天气泡：我的靠右（primaryContainer，头像在右），他人靠左，AI 用三级容器色。
/// 组内贴合（相邻圆角收小）、昵称仅组首、时间/已读仅组末。
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.content,
    required this.mine,
    required this.fromAi,
    required this.nickname,
    required this.avatar,
    required this.timestamp,
    this.myAvatar,
    this.showRead = false,
    this.groupStart = true,
    this.groupEnd = true,
    this.callRecord = false,
    this.callMedia,
    this.fileMeta,
    this.sendState = ChatSendState.sent,
    this.onRetry,
  });

  final String content;
  final bool mine;
  final bool fromAi;
  final String nickname;
  final String? avatar;
  final String timestamp;
  final String? myAvatar;
  final bool showRead;
  final bool groupStart;
  final bool groupEnd;
  final bool callRecord;
  final String? callMedia;
  final FileMessageMeta? fileMeta;
  final ChatSendState sendState;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = fromAi
        ? scheme.tertiaryContainer
        : (mine ? scheme.primary : scheme.surfaceContainerHigh);
    final foreground = fromAi
        ? scheme.onTertiaryContainer
        : (mine ? scheme.onPrimary : scheme.onSurface);

    // 所有气泡统一 10 圆角，分组只影响头像/昵称/时间显示
    const bubbleRadius = 10.0;

    final clock = _clockOf(timestamp);
    // 通话记录不需要已读/未读状态
    final showReadState = showRead && !callRecord;
    final showMeta = groupEnd && (clock.isNotEmpty || showReadState);

    return Padding(
      padding: EdgeInsets.only(top: 1, bottom: groupEnd ? 12 : 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: <Widget>[
          if (!mine) ...<Widget>[
            Avatar(url: avatar, name: nickname, size: 32),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: <Widget>[
                if (!mine && groupStart)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2, left: 2),
                    child: Text(
                      nickname,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (fileMeta != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: fileMeta!.image
                          ? _PrivateImageBubble(file: fileMeta!)
                          : _PrivateFileCard(file: fileMeta!),
                    ),
                  )
                else
                  Container(
                    constraints: const BoxConstraints(maxWidth: 300),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(bubbleRadius),
                    ),
                    child: callRecord
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                callMedia == 'video'
                                    ? Icons.videocam_outlined
                                    : Icons.call_outlined,
                                size: 16,
                                color: foreground,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  content,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            content,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: foreground,
                            ),
                          ),
                  ),
                if (!callRecord && sendState != ChatSendState.sent)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: GestureDetector(
                      onTap: sendState == ChatSendState.failed ? onRetry : null,
                      child: Text(
                        sendState == ChatSendState.sending
                            ? context.tr('发送中…')
                            : context.tr('发送失败，点击重试'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: sendState == ChatSendState.failed
                              ? scheme.error
                              : scheme.outline,
                        ),
                      ),
                    ),
                  ),
                if (showMeta)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (showReadState) ...<Widget>[
                          Text(
                            context.tr('已读'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                          if (clock.isNotEmpty) const SizedBox(width: 4),
                        ],
                        if (clock.isNotEmpty)
                          Text(
                            clock,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.outline,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (mine) ...<Widget>[
            const SizedBox(width: 8),
            Avatar(url: myAvatar, name: context.tr('我'), size: 32),
          ],
        ],
      ),
    );
  }
}

// ==================== 私信附件 ====================

Size _privateImageBubbleSize(FileMessageMeta file) {
  const maxWidth = 220.0;
  const maxHeight = 260.0;
  const minSide = 72.0;
  final width = file.width ?? 0;
  final height = file.height ?? 0;
  if (width <= 0 || height <= 0) {
    return const Size(maxWidth, 165);
  }
  final ratio = width / height;
  var displayWidth = maxWidth;
  var displayHeight = maxWidth / ratio;
  if (displayHeight > maxHeight) {
    displayHeight = maxHeight;
    displayWidth = maxHeight * ratio;
  }
  return Size(
    displayWidth.clamp(minSide, maxWidth),
    displayHeight.clamp(minSide, maxHeight),
  );
}

Size _privateImageContainSize(FileMessageMeta file, Size bounds) {
  final width = file.width ?? 0;
  final height = file.height ?? 0;
  if (width <= 0 || height <= 0 || bounds.width <= 0 || bounds.height <= 0) {
    return bounds;
  }
  final scale = math.min(bounds.width / width, bounds.height / height);
  return Size(width * scale, height * scale);
}

String _formatFileSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _downloadFileName(FileMessageMeta file, {String fallback = 'file'}) {
  final raw = file.name.trim();
  return sanitizeDocFileName(raw.isEmpty ? fallback : raw);
}

String _downloadMime(FileMessageMeta file) {
  final mime = file.mime.trim();
  return mime.isEmpty ? 'application/octet-stream' : mime;
}

IconData _fileKindIcon(FileMessageMeta file) {
  final mime = file.mime.toLowerCase();
  final name = file.name.toLowerCase();
  if (mime == 'application/pdf' || name.endsWith('.pdf')) {
    return Icons.picture_as_pdf_outlined;
  }
  if (mime.startsWith('audio/')) return Icons.audiotrack_outlined;
  if (mime.startsWith('video/')) return Icons.movie_outlined;
  if (mime.startsWith('image/')) return Icons.image_outlined;
  if (mime.contains('zip') ||
      mime.contains('compressed') ||
      mime.contains('tar') ||
      name.endsWith('.zip') ||
      name.endsWith('.rar') ||
      name.endsWith('.7z') ||
      name.endsWith('.tar.gz')) {
    return Icons.folder_zip_outlined;
  }
  if (mime.contains('word') ||
      mime.startsWith('text/') ||
      name.endsWith('.doc') ||
      name.endsWith('.docx') ||
      name.endsWith('.txt') ||
      name.endsWith('.md')) {
    return Icons.description_outlined;
  }
  return Icons.insert_drive_file_outlined;
}

String _fileErrorText(BuildContext context, Object error) {
  if (error is ApiException) return context.tr(error.message);
  final raw = error.toString();
  final text = raw.startsWith('Exception: ') ? raw.substring(11) : raw;
  return context.tr(text);
}

void _showChatSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _openPrivateImageViewer(
  BuildContext context,
  FileMessageMeta file,
) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _PrivateImageViewerPage(file: file),
    ),
  );
}

class _PrivateImageBubble extends StatelessWidget {
  const _PrivateImageBubble({required this.file});

  final FileMessageMeta file;

  @override
  Widget build(BuildContext context) {
    final size = _privateImageBubbleSize(file);
    return Tooltip(
      message: context.tr('查看图片'),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => unawaited(_openPrivateImageViewer(context, file)),
        child: _PrivateFileImage(
          file: file,
          width: size.width,
          height: size.height,
          borderRadius: 12,
        ),
      ),
    );
  }
}

class _PrivateFileCard extends ConsumerStatefulWidget {
  const _PrivateFileCard({required this.file});

  final FileMessageMeta file;

  @override
  ConsumerState<_PrivateFileCard> createState() => _PrivateFileCardState();
}

class _PrivateFileCardState extends ConsumerState<_PrivateFileCard> {
  bool _downloading = false;
  double? _progress;

  Future<void> _download() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _progress = null;
    });
    try {
      final bytes = await ref
          .read(chatFileRepositoryProvider)
          .downloadOriginal(
            widget.file.fileId,
            onReceiveProgress: (received, total) {
              if (!mounted || total <= 0) return;
              setState(() {
                _progress = (received / total).clamp(0.0, 1.0);
              });
            },
          );
      if (!mounted) return;
      if (bytes.isEmpty) {
        throw const ApiException('文件为空');
      }
      final saved = await saveDocFile(
        fileName: _downloadFileName(widget.file),
        bytes: bytes,
        mimeType: _downloadMime(widget.file),
      );
      if (!mounted) return;
      _showChatSnack(
        context,
        saved.isEmpty
            ? context.tr('已取消保存')
            : context.tr('已保存到 {path}', {'path': saved}),
      );
    } catch (error) {
      if (!mounted) return;
      _showChatSnack(
        context,
        context.tr('下载失败：{error}', {'error': _fileErrorText(context, error)}),
      );
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final file = widget.file;
    final tint = chatFileTint(file.name, file.mime);
    final hairline = 1 / MediaQuery.devicePixelRatioOf(context);
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.7),
          width: hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _downloading ? null : _download,
        child: SizedBox(
          width: 236,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  alignment: Alignment.center,
                  child: Icon(_fileKindIcon(file), size: 22, color: tint),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        file.name.isEmpty ? context.tr('未命名文件') : file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatFileSize(file.size),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: _downloading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            value: _progress,
                            color: scheme.primary,
                          ),
                        )
                      : Icon(
                          Icons.download_outlined,
                          size: 18,
                          color: scheme.onSurfaceVariant,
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

class _PrivateFileImage extends ConsumerStatefulWidget {
  const _PrivateFileImage({
    required this.file,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 12,
    this.onDark = false,
  });

  final FileMessageMeta file;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;
  final bool onDark;

  @override
  ConsumerState<_PrivateFileImage> createState() => _PrivateFileImageState();
}

class _PrivateFileImageState extends ConsumerState<_PrivateFileImage> {
  static const Duration _refreshLeeway = Duration(seconds: 120);

  int _attempt = 0;
  bool _refreshing = false;
  bool _refreshFailed = false;
  String? _refreshScheduledFor;

  String get _url => ChatFileRepository.previewUrl(widget.file.fileId);

  String _cacheKey(int? userId) =>
      'chat-file-preview:${userId ?? ''}:${widget.file.fileId}';

  Future<void> _refreshToken(String staleToken) async {
    try {
      final ok = await ref
          .read(authControllerProvider.notifier)
          .refresh(staleToken: staleToken);
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _refreshFailed = true;
          _refreshing = false;
        });
      } else {
        _refreshing = false;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _refreshFailed = true;
        _refreshing = false;
      });
    }
  }

  Future<void> _retry(int? userId) async {
    final token = ref.read(authControllerProvider)?.token;
    await CachedNetworkImage.evictFromCache(_url, cacheKey: _cacheKey(userId));
    if (!mounted) return;
    if (token != null &&
        token.isNotEmpty &&
        isTokenExpired(token, leeway: _refreshLeeway)) {
      await ref
          .read(authControllerProvider.notifier)
          .refresh(staleToken: token);
    }
    if (!mounted) return;
    setState(() {
      _attempt++;
      _refreshing = false;
      _refreshFailed = false;
      _refreshScheduledFor = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final token = ref.watch(
      authControllerProvider.select((session) => session?.token),
    );
    final userId = ref.watch(
      authControllerProvider.select((session) => session?.user?.id),
    );
    if (token == null || token.isEmpty) {
      return _placeholder(context, error: true);
    }
    if (isTokenExpired(token, leeway: _refreshLeeway)) {
      final scheduleKey = '$token:$_attempt';
      if (!_refreshFailed &&
          !_refreshing &&
          _refreshScheduledFor != scheduleKey) {
        _refreshScheduledFor = scheduleKey;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final current = ref.read(authControllerProvider)?.token;
          if (current != token) return;
          _refreshing = true;
          unawaited(_refreshToken(token));
        });
      }
      if (_refreshFailed) {
        return _placeholder(
          context,
          error: true,
          onRetry: () => unawaited(_retry(userId)),
        );
      }
      return _placeholder(context, loading: true);
    }

    final url = _url;
    final cacheKey = _cacheKey(userId);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final logicalWidth = widget.width;
    final decodeWidth =
        logicalWidth != null && logicalWidth.isFinite && logicalWidth > 0
        ? (logicalWidth * dpr).round()
        : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: CachedNetworkImage(
        key: ValueKey<String>('$cacheKey:$token:$_attempt'),
        imageUrl: url,
        cacheKey: cacheKey,
        httpHeaders: <String, String>{'Authorization': 'Bearer $token'},
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        memCacheWidth: decodeWidth,
        maxWidthDiskCache: decodeWidth,
        fadeInDuration: const Duration(milliseconds: 150),
        fadeOutDuration: const Duration(milliseconds: 100),
        placeholder: (context, url) => _placeholder(context, loading: true),
        errorWidget: (context, url, error) => _placeholder(
          context,
          error: true,
          onRetry: () => unawaited(_retry(userId)),
        ),
      ),
    );
  }

  Widget _placeholder(
    BuildContext context, {
    bool error = false,
    bool loading = false,
    VoidCallback? onRetry,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final width = widget.width ?? 220;
    final height = widget.height ?? 160;
    final foreground = widget.onDark ? Colors.white : scheme.onSurfaceVariant;
    final background = widget.onDark
        ? Colors.white.withValues(alpha: 0.08)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.55);
    final child = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                error ? Icons.broken_image_outlined : Icons.image_outlined,
                size: 24,
                color: foreground,
              ),
              if (onRetry != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  context.tr('重试'),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: foreground),
                ),
              ],
            ],
          );
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      alignment: Alignment.center,
      child: child,
    );
    if (onRetry == null) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onRetry,
      child: box,
    );
  }
}

class _PrivateImageViewerPage extends ConsumerStatefulWidget {
  const _PrivateImageViewerPage({required this.file});

  final FileMessageMeta file;

  @override
  ConsumerState<_PrivateImageViewerPage> createState() =>
      _PrivateImageViewerPageState();
}

class _PrivateImageViewerPageState
    extends ConsumerState<_PrivateImageViewerPage> {
  bool _saving = false;
  double? _progress;

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveOriginal() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _progress = null;
    });
    try {
      final bytes = await ref
          .read(chatFileRepositoryProvider)
          .downloadOriginal(
            widget.file.fileId,
            onReceiveProgress: (received, total) {
              if (!mounted || total <= 0) return;
              setState(() {
                _progress = (received / total).clamp(0.0, 1.0);
              });
            },
          );
      if (!mounted) return;
      if (bytes.isEmpty) {
        throw const ApiException('文件为空');
      }
      final saved = await saveDocFile(
        fileName: _downloadFileName(widget.file, fallback: 'image'),
        bytes: bytes,
        mimeType: _downloadMime(widget.file),
      );
      if (!mounted) return;
      _showSnack(
        saved.isEmpty
            ? context.tr('已取消保存')
            : context.tr('已保存到 {path}', {'path': saved}),
      );
    } catch (error) {
      if (!mounted) return;
      _showSnack(
        context.tr('下载失败：{error}', {'error': _fileErrorText(context, error)}),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = _privateImageContainSize(
                    file,
                    constraints.biggest,
                  );
                  return Center(
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: SizedBox(
                        width: size.width,
                        height: size.height,
                        child: _PrivateFileImage(
                          file: file,
                          width: size.width,
                          height: size.height,
                          fit: BoxFit.contain,
                          borderRadius: 0,
                          onDark: true,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: context.tr('关闭预览'),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _saving ? null : _saveOriginal,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white54,
                      ),
                      icon: _saving
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: _progress,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.download_outlined),
                      label: Text(context.tr('保存原图')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== 时间工具 ====================

ChatUser? _findChatUser(List<ChatUser> users, int id) {
  for (final user in users) {
    if (user.id == id) return user;
  }
  return null;
}

DateTime? _parseChatTime(String timestamp) {
  if (timestamp.trim().isEmpty) return null;
  return DateTime.tryParse(timestamp)?.toLocal();
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _clock(ChatMsgLike message) => _clockOf(message.timestamp);

String _clockOf(String timestamp) => formatTime(_parseChatTime(timestamp));

/// 日期胶囊文案：今天 / 昨天 / X月X日（跨年带年份）。
String _dateLabel(DateTime time) {
  final now = DateTime.now();
  // 用 UTC 零点求天数差，避免夏令时导致的 23/25 小时误差。
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(time.year, time.month, time.day)).inDays;
  if (days == 0) return L10n.tr('今天');
  if (days == 1) return L10n.tr('昨天');
  if (time.year == now.year) {
    return L10n.tr('{m}月{d}日', {'m': time.month, 'd': time.day});
  }
  return L10n.tr('{y}年{m}月{d}日', {
    'y': time.year,
    'm': time.month,
    'd': time.day,
  });
}
