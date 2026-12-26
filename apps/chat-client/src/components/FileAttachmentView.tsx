import React, { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  AlertCircle,
  Download,
  File,
  FileArchive,
  FileImage,
  FileText,
  Loader2,
  RotateCw,
  X,
} from 'lucide-react';
import { useChat } from '../contexts/ChatContext';
import { useToast } from '@/components/ui/toast';
import type { FileMessageMeta } from '../types';
import {
  downloadAttachment,
  formatFileSize,
  getFileCategory,
  loadPreviewUrl,
} from '../lib/attachment';

interface FileAttachmentViewProps {
  meta: FileMessageMeta;
}

const FileTypeIcon: React.FC<{ name: string; className?: string }> = ({ name, className = 'h-5 w-5' }) => {
  switch (getFileCategory(name)) {
    case 'archive':
      return <FileArchive className={className} />;
    case 'document':
      return <FileText className={className} />;
    case 'image':
      return <FileImage className={className} />;
    default:
      return <File className={className} />;
  }
};

const FileAttachmentView: React.FC<FileAttachmentViewProps> = ({ meta }) => {
  const { token } = useChat();
  const { showToast } = useToast();
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  const [previewError, setPreviewError] = useState<string | null>(null);
  const [retryTick, setRetryTick] = useState(0);
  const [lightboxOpen, setLightboxOpen] = useState(false);
  const [downloading, setDownloading] = useState(false);

  useEffect(() => {
    if (!meta.image) return;
    let cancelled = false;
    setPreviewUrl(null);
    setPreviewError(null);
    loadPreviewUrl(meta.fileId, token)
      .then((url) => {
        if (!cancelled) setPreviewUrl(url);
      })
      .catch((error) => {
        if (!cancelled) {
          setPreviewError(error instanceof Error ? error.message : '图片加载失败');
        }
      });
    return () => {
      cancelled = true;
    };
  }, [meta.fileId, meta.image, token, retryTick]);

  useEffect(() => {
    if (!lightboxOpen) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setLightboxOpen(false);
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [lightboxOpen]);

  const handleDownload = async () => {
    if (downloading) return;
    setDownloading(true);
    try {
      await downloadAttachment(meta.fileId, token, meta.name);
    } catch (error) {
      showToast(error instanceof Error ? error.message : '文件下载失败', 'error');
    } finally {
      setDownloading(false);
    }
  };

  if (meta.image) {
    if (previewError) {
      return (
        <div className="flex items-center gap-2 text-xs">
          <AlertCircle className="h-4 w-4 shrink-0 opacity-70" />
          <span className="opacity-80">图片加载失败</span>
          <button
            type="button"
            onClick={() => {
              setPreviewUrl(null);
              setRetryTick((n) => n + 1);
            }}
            className="inline-flex items-center gap-1 rounded-md px-1.5 py-0.5 opacity-80 hover:opacity-100 hover:bg-black/10"
            title="重试"
          >
            <RotateCw className="h-3 w-3" />
            重试
          </button>
        </div>
      );
    }
    if (!previewUrl) {
      const ratio = meta.width && meta.height ? `${meta.width} / ${meta.height}` : '4 / 3';
      return (
        <div
          className="flex w-[200px] max-w-full items-center justify-center rounded-lg bg-current/10"
          style={{ aspectRatio: ratio, maxHeight: 260 }}
          title={meta.name}
        >
          <Loader2 className="h-5 w-5 animate-spin opacity-50" />
        </div>
      );
    }
    return (
      <>
        <button
          type="button"
          onClick={() => setLightboxOpen(true)}
          className="block max-w-full cursor-zoom-in overflow-hidden rounded-lg focus:outline-none focus-visible:ring-2 focus-visible:ring-current/40"
          title="点击查看大图"
        >
          <img
            src={previewUrl}
            alt={meta.name}
            className="block max-h-[280px] w-auto max-w-[min(240px,60vw)] object-cover"
            draggable={false}
          />
        </button>
        {lightboxOpen &&
          createPortal(
            <div
              className="fixed inset-0 z-[120] flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
              onClick={() => setLightboxOpen(false)}
            >
              <div
                className="relative flex max-h-full max-w-full flex-col items-center"
                onClick={(event) => event.stopPropagation()}
              >
                <img
                  src={previewUrl}
                  alt={meta.name}
                  className="max-h-[82vh] max-w-[90vw] rounded-lg object-contain shadow-2xl"
                  draggable={false}
                />
                <div className="mt-3 flex items-center gap-2">
                  <span className="max-w-[220px] truncate text-xs text-white/80">{meta.name}</span>
                  <button
                    type="button"
                    onClick={handleDownload}
                    disabled={downloading}
                    className="inline-flex items-center gap-1 rounded-full bg-white/15 px-3 py-1 text-xs text-white hover:bg-white/25 disabled:opacity-50"
                  >
                    {downloading ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Download className="h-3.5 w-3.5" />}
                    下载原图
                  </button>
                </div>
                <button
                  type="button"
                  onClick={() => setLightboxOpen(false)}
                  className="absolute -right-2 -top-2 flex h-8 w-8 items-center justify-center rounded-full bg-black/60 text-white hover:bg-black/80"
                  title="关闭"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
            </div>,
            document.body
          )}
      </>
    );
  }

  return (
    <button
      type="button"
      onClick={handleDownload}
      disabled={downloading}
      className="flex min-w-[150px] max-w-[260px] items-center gap-2.5 text-left disabled:opacity-70"
      title="下载文件"
    >
      <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-current/10">
        <FileTypeIcon name={meta.name} />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-xs font-medium">{meta.name}</span>
        <span className="block text-3xs opacity-60">{formatFileSize(meta.size)}</span>
      </span>
      <span className="shrink-0 opacity-70">
        {downloading ? (
          <Loader2 className="h-4 w-4 animate-spin" />
        ) : (
          <Download className="h-4 w-4" />
        )}
      </span>
    </button>
  );
};

export default FileAttachmentView;
