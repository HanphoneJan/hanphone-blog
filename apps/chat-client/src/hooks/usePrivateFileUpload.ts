import { useCallback, useState } from 'react';
import { useChat } from '../contexts/ChatContext';
import { useToast } from '@/components/ui/toast';
import { MAX_UPLOAD_SIZE } from '../lib/attachment';
import { authService } from '../utils/authService';
import type { UploadedFile } from '../types';

export interface UploadState {
  uploading: boolean;
  percent: number;
  fileName: string;
}

const IDLE: UploadState = { uploading: false, percent: 0, fileName: '' };

export function usePrivateFileUpload() {
  const { token } = useChat();
  const { showToast } = useToast();
  const [uploadState, setUploadState] = useState<UploadState>(IDLE);

  const uploadFile = useCallback(
    async (file: File, onUploaded: (file: UploadedFile) => void) => {
      if (!token) {
        showToast('登录已失效，请重新登录', 'error');
        return;
      }
      if (!file || file.size === 0) {
        showToast('不能发送空文件', 'warning');
        return;
      }
      if (file.size > MAX_UPLOAD_SIZE) {
        showToast('文件大小不能超过 20MB', 'error');
        return;
      }

      setUploadState({ uploading: true, percent: 0, fileName: file.name || '文件' });
      try {
        const result = await authService.uploadChatFile(
          token,
          file,
          (percent) => {
            setUploadState((prev) => (prev.uploading ? { ...prev, percent } : prev));
          },
          'private'
        );
        if (!result.success || !result.file) {
          showToast(result.message || '文件上传失败', 'error');
          setUploadState(IDLE);
          return;
        }
        setUploadState(IDLE);
        onUploaded(result.file);
      } catch (error) {
        showToast(error instanceof Error ? error.message : '文件上传失败', 'error');
        setUploadState(IDLE);
      }
    },
    [token, showToast]
  );

  return { uploadState, uploadFile };
}
