import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/i18n/l10n.dart';
import '../../core/platform/doc_file_actions.dart';
import '../../core/platform/link_opener.dart';
import '../../core/reader/reader_preferences.dart';
import '../../data/model/doc.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/remote_image.dart';

typedef _RenderKey = ({String docId, int tick});

final docRenderProvider = FutureProvider.autoDispose
    .family<DocRender, _RenderKey>((ref, key) async {
      return ref.watch(docRepositoryProvider).render(key.docId);
    });

final docRawHtmlProvider = FutureProvider.autoDispose.family<String, String>((
  ref,
  docId,
) async {
  return ref.watch(docRepositoryProvider).rawHtml(docId);
});

typedef _PdfKey = ({String docId, bool force});

final docPdfFileProvider = FutureProvider.autoDispose
    .family<File, _PdfKey>((ref, key) async {
      return ref.watch(docRepositoryProvider).pdfFile(key.docId, force: key.force);
    });

/// 文库统一阅读页：
/// - docx / md：拉取服务端统一渲染的清洗后 HTML，纯 Dart 渲染（桌面/移动一致）；
/// - html 单页：移动端用 WebView 渲染原始页面（与 Android 原生一致，保留完整样式/交互），
///   桌面无 WebView 时回退到纯 Dart 渲染清洗后的 HTML；
/// - pdf：下载到临时目录缓存后用 pdfrx（PDFium）内嵌阅读，支持缩放与翻页；
/// - 顶栏统一提供「下载到本机」与「用其他应用打开」。
class DocReaderScreen extends ConsumerStatefulWidget {
  const DocReaderScreen({
    super.key,
    required this.docId,
    required this.title,
    required this.type,
  });

  final String docId;
  final String title;
  final String type;

  @override
  ConsumerState<DocReaderScreen> createState() => _DocReaderScreenState();
}

class _DocReaderScreenState extends ConsumerState<DocReaderScreen> {
  int _tick = 0;
  bool _downloading = false;
  bool _opening = false;
  final ScrollController _textScroll = ScrollController();
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0);
  final PdfViewerController _pdfController = PdfViewerController();
  ReaderPreferences _prefs = const ReaderPreferences();
  double _savedProgress = 0;
  double _lastSavedProgress = -1;
  bool _localLoaded = false;
  bool _textRestored = false;
  bool _pdfReady = false;
  bool _pdfRestored = false;
  int _pdfPageCount = 0;
  int _pdfCurrentPage = 1;
  Timer? _restoreTimer;

  String get _type => widget.type.replaceFirst('.', '').toLowerCase();

  String get _ext => _type.isEmpty ? 'bin' : _type;

  String get _fileName => sanitizeDocFileName(
    '${widget.title.trim().isEmpty ? widget.docId : widget.title}.$_ext',
  );

  String get _mimeType => docMimeType(_ext);

  bool get _isHtml => _type == 'html' || _type == 'htm';

  bool get _useMobileWebView =>
      _isHtml && (Platform.isAndroid || Platform.isIOS);

  bool get _showReaderSettings => _type != 'pdf' && !_isHtml;

  @override
  void initState() {
    super.initState();
    _textScroll.addListener(_onTextScroll);
    _loadLocalState();
  }

  @override
  void dispose() {
    _restoreTimer?.cancel();
    _textScroll.removeListener(_onTextScroll);
    _textScroll.dispose();
    _progressNotifier.dispose();
    super.dispose();
  }

  Future<void> _loadLocalState() async {
    final prefs = await loadReaderPreferences();
    final saved = await DocProgressStore.progress(widget.docId);
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _savedProgress = saved.clamp(0.0, 1.0);
      _localLoaded = true;
    });
    _progressNotifier.value = _savedProgress;
    _scheduleTextRestore();
    _maybeRestorePdf();
  }

  void _onTextScroll() {
    if (!_textScroll.hasClients) return;
    final position = _textScroll.position;
    final max = position.maxScrollExtent;
    final p = max > 0 ? (position.pixels / max).clamp(0.0, 1.0) : 0.0;
    if ((p - _progressNotifier.value).abs() >= 0.002 || p == 0 || p == 1) {
      _progressNotifier.value = p;
    }
    if ((p - _lastSavedProgress).abs() >= 0.01) {
      _lastSavedProgress = p;
      DocProgressStore.save(widget.docId, p);
    }
  }

  void _scheduleTextRestore() {
    if (_type == 'pdf' || _useMobileWebView) return;
    _restoreTimer?.cancel();
    var attempts = 0;
    void tryRestore() {
      if (!mounted || _textRestored || !_localLoaded) return;
      if (_savedProgress <= 0 || !_textScroll.hasClients) {
        if (attempts++ < 40) {
          _restoreTimer = Timer(const Duration(milliseconds: 100), tryRestore);
        }
        return;
      }
      final max = _textScroll.position.maxScrollExtent;
      if (max <= 0) {
        if (attempts++ < 40) {
          _restoreTimer = Timer(const Duration(milliseconds: 100), tryRestore);
        }
        return;
      }
      _textRestored = true;
      _textScroll.jumpTo((max * _savedProgress).clamp(0.0, max));
      _progressNotifier.value = _savedProgress;
    }

    tryRestore();
  }

  void _maybeRestorePdf() {
    if (_type != 'pdf' ||
        _pdfRestored ||
        !_localLoaded ||
        !_pdfReady ||
        _pdfPageCount <= 1 ||
        _savedProgress <= 0) {
      return;
    }
    _pdfRestored = true;
    final raw = ((_pdfPageCount - 1) * _savedProgress).round() + 1;
    final page = raw < 1 ? 1 : (raw > _pdfPageCount ? _pdfPageCount : raw);
    _pdfController.goToPage(pageNumber: page);
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => _ReaderSettingsSheet(
          prefs: _prefs,
          onChanged: (next) {
            setState(() => _prefs = next);
            setSheetState(() {});
            saveReaderPreferences(next);
          },
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    setState(() => _tick++);
    try {
      if (_type == 'pdf') {
        await ref.read(docPdfFileProvider((docId: widget.docId, force: true)).future);
      } else if (_useMobileWebView) {
        ref.invalidate(docRawHtmlProvider(widget.docId));
        await ref.read(docRawHtmlProvider(widget.docId).future);
      } else {
        await ref.read(docRenderProvider((docId: widget.docId, tick: _tick)).future);
      }
    } catch (_) {
      // 错误态由 FutureProvider 负责展示。
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final bytes = await ref.read(docRepositoryProvider).fileBytes(widget.docId);
      if (!mounted) return;
      if (bytes.isEmpty) throw Exception('文件为空');
      final saved = await saveDocFile(
        fileName: _fileName,
        bytes: bytes,
        mimeType: _mimeType,
      );
      if (!mounted) return;
      if (saved.isEmpty) {
        _showMessage(context.tr('已取消保存'));
      } else {
        _showMessage(context.tr('已保存到 {path}', {'path': saved}));
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('${context.tr('下载失败')}: $error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _openWithOtherApp() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final bytes = await ref.read(docRepositoryProvider).fileBytes(widget.docId);
      if (!mounted) return;
      if (bytes.isEmpty) throw Exception('文件为空');
      await openDocWithOtherApp(
        fileName: _fileName,
        bytes: bytes,
        mimeType: _mimeType,
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('${context.tr('打开失败')}: $error');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Widget _actionProgress() => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final busy = _downloading || _opening;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: Text(
          widget.title.isEmpty ? context.tr('文档') : widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          if (_showReaderSettings)
            IconButton(
              tooltip: context.tr('阅读设置'),
              onPressed: _openSettings,
              icon: const Text(
                'Aa',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          IconButton(
            tooltip: context.tr('用其他应用打开'),
            onPressed: busy ? null : _openWithOtherApp,
            icon: _opening
                ? _actionProgress()
                : const Icon(Icons.open_in_new_outlined),
          ),
          IconButton(
            tooltip: context.tr('下载到本机'),
            onPressed: busy ? null : _download,
            icon: _downloading
                ? _actionProgress()
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          ValueListenableBuilder<double>(
            valueListenable: _progressNotifier,
            builder: (context, value, child) => LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 2,
            ),
          ),
          Expanded(
            child: !_localLoaded
                ? const Center(child: CircularProgressIndicator())
                : _type == 'pdf'
                ? _buildPdf(context)
                : _useMobileWebView
                ? _buildMobileHtml(context)
                : _buildText(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileHtml(BuildContext context) {
    final async = ref.watch(docRawHtmlProvider(widget.docId));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(
        child: AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(docRawHtmlProvider(widget.docId)),
        ),
      ),
      data: (html) => _HtmlWebView(
        html: html,
        initialProgress: _savedProgress,
        onProgress: (progress) {
          _progressNotifier.value = progress;
          if ((progress - _lastSavedProgress).abs() >= 0.01) {
            _lastSavedProgress = progress;
            DocProgressStore.save(widget.docId, progress);
          }
        },
        onOpenUrl: (url) async {
          final uri = Uri.tryParse(url);
          if (uri == null) return;
          await ref.read(linkOpenerProvider).open(uri);
        },
      ),
    );
  }

  Widget _buildText(BuildContext context) {
    final async = ref.watch(
      docRenderProvider((docId: widget.docId, tick: _tick)),
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = _readerPalette(_prefs.theme, scheme);
    final bodySize = _prefs.fontSize.toDouble();
    final bodyHeight = bodySize * _prefs.lineHeight;
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          bodyColor: palette.text,
          displayColor: palette.text,
        ),
      ),
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          controller: _textScroll,
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            ContentWidth(
              maxWidth: 860,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: async.when(
                loading: () => const _ReaderSkeleton(),
                error: (error, stackTrace) => AppErrorView(
                  message: error.toString(),
                  onRetry: () => setState(() => _tick++),
                ),
                data: (doc) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _scheduleTextRestore();
                  });
                  final html = doc.html.trim();
                  if (html.isEmpty) {
                    return Text(
                      context.tr('暂无内容'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.muted,
                      ),
                    );
                  }
                  return Container(
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: HtmlWidget(
                      html,
                      materialThemeMode: MaterialThemeMode.materialUi,
                      textStyle: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: bodySize,
                        height: bodyHeight / bodySize,
                        color: palette.text,
                      ),
                      customStylesBuilder: (element) {
                        final fs = _prefs.fontSize;
                        switch (element.localName) {
                          case 'h1':
                            return <String, String>{
                              'font-size': '${(fs * 1.625).round()}px',
                              'margin': '0 0 12px',
                            };
                          case 'h2':
                            return <String, String>{
                              'font-size': '${(fs * 1.375).round()}px',
                              'margin': '26px 0 10px',
                            };
                          case 'h3':
                            return <String, String>{
                              'font-size': '${(fs * 1.1875).round()}px',
                              'margin': '20px 0 8px',
                            };
                          case 'a':
                            return <String, String>{'color': palette.primaryCss};
                          case 'blockquote':
                            return <String, String>{
                              'color': palette.mutedCss,
                              'background-color': palette.codeBackgroundCss,
                            };
                          case 'table':
                            return <String, String>{
                              'border-collapse': 'collapse',
                              'width': '100%',
                              'margin': '12px 0',
                            };
                          case 'th':
                            return <String, String>{
                              'border': '1px solid ${palette.borderCss}',
                              'padding': '6px 8px',
                              'background-color': palette.codeBackgroundCss,
                              'font-weight': '600',
                            };
                          case 'td':
                            return <String, String>{
                              'border': '1px solid ${palette.borderCss}',
                              'padding': '6px 8px',
                            };
                        }
                        return null;
                      },
                      onTapUrl: (url) async {
                        final uri = Uri.tryParse(url);
                        if (uri == null) return false;
                        await ref.read(linkOpenerProvider).open(uri);
                        return true;
                      },
                      customWidgetBuilder: (element) {
                        if (element.localName == 'img') {
                          final src = element.attributes['src'] ?? '';
                          if (src.isEmpty) return null;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: RemoteImage(
                              url: src,
                              fit: BoxFit.fitWidth,
                              borderRadius: 8,
                            ),
                          );
                        }
                        return null;
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdf(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(
      docPdfFileProvider((docId: widget.docId, force: _tick > 0)),
    );
    return async.when(
      loading: () => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              context.tr('正在加载 PDF…'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      error: (error, stackTrace) => Center(
        child: AppErrorView(
          message: '${context.tr('加载 PDF 失败')}: $error',
          onRetry: () => setState(() => _tick++),
        ),
      ),
      data: (file) => Stack(
        children: <Widget>[
          PdfViewer.file(
            file.path,
            key: ValueKey<String>('${file.path}-$_tick'),
            controller: _pdfController,
            params: PdfViewerParams(
              backgroundColor: scheme.surface,
              pageDropShadow: BoxShadow(
                color: scheme.shadow.withValues(alpha: 0.12),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
              onViewerReady: (document, controller) {
                _pdfReady = true;
                _pdfPageCount = document.pages.length;
                if (mounted) {
                  setState(() {
                    _pdfCurrentPage = _pdfCurrentPage.clamp(
                      1,
                      _pdfPageCount > 0 ? _pdfPageCount : 1,
                    );
                  });
                }
                _maybeRestorePdf();
              },
              onPageChanged: (pageNumber) {
                if (pageNumber == null || _pdfPageCount <= 0) return;
                if (mounted) {
                  setState(() => _pdfCurrentPage = pageNumber);
                }
                final p = _pdfPageCount > 1
                    ? (pageNumber - 1) / (_pdfPageCount - 1)
                    : 0.0;
                _progressNotifier.value = p.clamp(0.0, 1.0);
                DocProgressStore.save(widget.docId, p);
              },
              loadingBannerBuilder: (context, bytesDownloaded, totalBytes) =>
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const CircularProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(
                          context.tr('正在加载 PDF…'),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
              errorBannerBuilder: (context, error, stackTrace, documentRef) =>
                  Center(
                    child: AppErrorView(
                      message: '${context.tr('加载 PDF 失败')}: $error',
                      onRetry: () => setState(() => _tick++),
                    ),
                  ),
            ),
          ),
          if (_pdfPageCount > 0)
            Positioned(
              left: 16,
              bottom: 16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.12),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  child: Text(
                    '$_pdfCurrentPage / $_pdfPageCount',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReaderPalette {
  const _ReaderPalette({
    required this.background,
    required this.text,
    required this.muted,
    required this.primary,
    required this.codeBackground,
    required this.border,
  });

  final Color background;
  final Color text;
  final Color muted;
  final Color primary;
  final Color codeBackground;
  final Color border;

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  String get primaryCss => _hex(primary);

  String get mutedCss => _hex(muted);

  String get codeBackgroundCss => _hex(codeBackground);

  String get borderCss => _hex(border);
}

_ReaderPalette _readerPalette(String theme, ColorScheme scheme) {
  return switch (theme) {
    'light' => const _ReaderPalette(
      background: Color(0xFFFFFFFF),
      text: Color(0xFF0F172A),
      muted: Color(0xFF64748B),
      primary: Color(0xFF2563EB),
      codeBackground: Color(0xFFF8FAFC),
      border: Color(0xFFCBD5E1),
    ),
    'sepia' => const _ReaderPalette(
      background: Color(0xFFF7F1E3),
      text: Color(0xFF3D3324),
      muted: Color(0xFF70593D),
      primary: Color(0xFF966628),
      codeBackground: Color(0xFFEBE1CB),
      border: Color(0xFFC9B89A),
    ),
    'dark' => const _ReaderPalette(
      background: Color(0xFF111318),
      text: Color(0xFFD9DDE5),
      muted: Color(0xFF9199A6),
      primary: Color(0xFF7DAAFF),
      codeBackground: Color(0xFF1C1F26),
      border: Color(0xFF4B5566),
    ),
    _ => _ReaderPalette(
      background: scheme.surface,
      text: scheme.onSurface,
      muted: scheme.onSurfaceVariant,
      primary: scheme.primary,
      codeBackground: scheme.surfaceContainerHighest,
      border: scheme.outline.withValues(alpha: 0.55),
    ),
  };
}

class _ReaderSettingsSheet extends StatelessWidget {
  const _ReaderSettingsSheet({required this.prefs, required this.onChanged});

  final ReaderPreferences prefs;
  final ValueChanged<ReaderPreferences> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  context.tr('阅读设置'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => onChanged(const ReaderPreferences()),
                  child: Text(context.tr('恢复默认')),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Text(context.tr('字号')),
                const SizedBox(width: 12),
                IconButton(
                  onPressed: prefs.fontSize > ReaderPreferences.minFontSize
                      ? () => onChanged(prefs.copyWith(fontSize: prefs.fontSize - 1))
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                Text(
                  '${prefs.fontSize}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  onPressed: prefs.fontSize < ReaderPreferences.maxFontSize
                      ? () => onChanged(prefs.copyWith(fontSize: prefs.fontSize + 1))
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(context.tr('行距')),
                for (final item in const <(double, String)>[
                  (1.5, '紧凑'),
                  (1.75, '标准'),
                  (2.0, '宽松'),
                ])
                  ChoiceChip(
                    label: Text(context.tr(item.$2)),
                    selected: (prefs.lineHeight - item.$1).abs() < 0.01,
                    onSelected: (_) =>
                        onChanged(prefs.copyWith(lineHeight: item.$1)),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(context.tr('背景')),
                for (final item in const <(String, String)>[
                  ('auto', '跟随'),
                  ('light', '白'),
                  ('sepia', '护眼'),
                  ('dark', '夜间'),
                ])
                  ChoiceChip(
                    label: Text(context.tr(item.$2)),
                    selected: prefs.theme == item.$1,
                    onSelected: (_) => onChanged(prefs.copyWith(theme: item.$1)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 移动端 WebView：渲染原始 HTML 单页（保留 Tailwind / 交互脚本），
/// 不注册任何 JS 通道，外链交给系统浏览器。
class _HtmlWebView extends StatefulWidget {
  const _HtmlWebView({
    required this.html,
    required this.onOpenUrl,
    required this.initialProgress,
    required this.onProgress,
  });

  final String html;
  final Future<void> Function(String url) onOpenUrl;
  final double initialProgress;
  final ValueChanged<double> onProgress;

  @override
  State<_HtmlWebView> createState() => _HtmlWebViewState();
}

class _HtmlWebViewState extends State<_HtmlWebView> {
  late final WebViewController _controller;
  late final String? _baseHref;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    final baseMatch = RegExp(
      r'''<base\s+href=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(widget.html);
    _baseHref = baseMatch?.group(1);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..addJavaScriptChannel(
        'DocReader',
        onMessageReceived: (message) {
          final value = double.tryParse(message.message);
          if (value != null) widget.onProgress(value.clamp(0.0, 1.0));
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageFinished: (_) {
            _installProgressScript();
          },
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null &&
                (uri.scheme == 'http' || uri.scheme == 'https')) {
              // 单页内的 #锚点：直接在 WebView 内滚动，不要跳外部浏览器
              final base = _baseHref;
              if (base != null &&
                  request.url.startsWith(base) &&
                  uri.fragment.isNotEmpty) {
                final id = uri.fragment.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
                _controller.runJavaScript(
                  "document.getElementById('$id')?.scrollIntoView({behavior:'smooth'})",
                );
                return NavigationDecision.prevent;
              }
              widget.onOpenUrl(request.url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadHtmlString(widget.html);
  }

  void _installProgressScript() {
    final target = widget.initialProgress.clamp(0.0, 1.0);
    _controller.runJavaScript('''
(function () {
  var target = $target;
  function restore() {
    var max = document.documentElement.scrollHeight - window.innerHeight;
    if (max > 0 && target > 0 && Math.abs((window.scrollY || 0) / max - target) > 0.02) {
      window.scrollTo(0, Math.round(max * target));
    }
  }
  setTimeout(restore, 200);
  setTimeout(restore, 900);
  if (document.readyState === 'complete') restore();
  else window.addEventListener('load', restore, { once: true });
  if (window.__docReaderInstalled) return;
  window.__docReaderInstalled = true;
  var last = -1;
  window.addEventListener('scroll', function () {
    var max = document.documentElement.scrollHeight - window.innerHeight;
    var p = max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)) : 0;
    if (Math.abs(p - last) >= 0.01 || p === 0 || p === 1) {
      last = p;
      if (window.DocReader) window.DocReader.postMessage(String(p));
    }
  });
})();
''');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        if (_progress > 0 && _progress < 100)
          LinearProgressIndicator(value: _progress / 100),
        Expanded(child: WebViewWidget(controller: _controller)),
      ],
    );
  }
}

class _ReaderSkeleton extends StatelessWidget {
  const _ReaderSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SkeletonBox(height: 22, radius: 4),
        SizedBox(height: 14),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: 0.7,
          child: SkeletonBox(height: 13, radius: 4),
        ),
        SizedBox(height: 20),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: 0.55,
          child: SkeletonBox(height: 13, radius: 4),
        ),
      ],
    );
  }
}
