import React, { useCallback, useRef } from 'react';

function extractFile(data: DataTransfer | null): File | null {
  if (!data) return null;
  if (data.files && data.files.length > 0) return data.files[0];
  for (const item of Array.from(data.items || [])) {
    if (item.kind === 'file') {
      const file = item.getAsFile();
      if (file) return file;
    }
  }
  return null;
}

/** 会话页：支持粘贴截图 / 拖拽文件（仅私信页面调用；公共聊天室暂不开放） */
export function useFilePasteDrop(onFile: (file: File) => void, enabled: boolean) {
  const onFileRef = useRef(onFile);
  const enabledRef = useRef(enabled);
  onFileRef.current = onFile;
  enabledRef.current = enabled;

  const onPaste = useCallback((event: React.ClipboardEvent) => {
    if (!enabledRef.current) return;
    const file = extractFile(event.clipboardData);
    if (!file) return;
    event.preventDefault();
    onFileRef.current(file);
  }, []);

  const onDrop = useCallback((event: React.DragEvent) => {
    if (!enabledRef.current) return;
    const hasFile = Array.from(event.dataTransfer?.types || []).includes('Files');
    if (!hasFile) return;
    event.preventDefault();
    const file = extractFile(event.dataTransfer);
    if (file) onFileRef.current(file);
  }, []);

  const onDragOver = useCallback((event: React.DragEvent) => {
    if (!enabledRef.current) return;
    const hasFile = Array.from(event.dataTransfer?.types || []).includes('Files');
    if (hasFile) event.preventDefault();
  }, []);

  return { onPaste, onDrop, onDragOver };
}
