import React, { useRef } from 'react';
import { Paperclip } from 'lucide-react';
import { Button } from '@/components/ui/button';

interface FileAttachButtonProps {
  disabled?: boolean;
  onFile: (file: File) => void;
  title?: string;
  className?: string;
}

const FileAttachButton: React.FC<FileAttachButtonProps> = ({
  disabled,
  onFile,
  title = '发送文件',
  className = '',
}) => {
  const inputRef = useRef<HTMLInputElement>(null);

  return (
    <>
      <Button
        type="button"
        variant="ghost"
        size="icon"
        disabled={disabled}
        onClick={() => inputRef.current?.click()}
        title={title}
        className={`shrink-0 h-[38px] w-[38px] rounded-full text-text-s hover:text-text-p disabled:opacity-40 ${className}`}
      >
        <Paperclip className="h-5 w-5" />
      </Button>
      <input
        ref={inputRef}
        type="file"
        className="hidden"
        disabled={disabled}
        onChange={(event) => {
          const file = event.target.files?.[0];
          // 允许重复选择同一个文件
          event.target.value = '';
          if (file) onFile(file);
        }}
      />
    </>
  );
};

export default FileAttachButton;
