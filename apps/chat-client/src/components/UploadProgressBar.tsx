import React from 'react';
import type { UploadState } from '../hooks/usePrivateFileUpload';

const UploadProgressBar: React.FC<{ state: UploadState }> = ({ state }) => {
  if (!state.uploading) return null;
  return (
    <div className="max-w-4xl mx-auto mb-2 flex items-center gap-2 text-3xs text-text-s">
      <span className="truncate max-w-[45%]" title={state.fileName}>
        正在上传 {state.fileName}
      </span>
      <div className="flex-1 h-1 rounded-full bg-border overflow-hidden">
        <div
          className="h-full rounded-full bg-sent transition-all duration-150"
          style={{ width: `${state.percent}%` }}
        />
      </div>
      <span className="w-8 text-right tabular-nums">{state.percent}%</span>
    </div>
  );
};

export default UploadProgressBar;
