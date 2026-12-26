import React, { useRef, useState } from 'react';
import { CirclePlus, FileText, Image as ImageIcon } from 'lucide-react';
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
  const [menuOpen, setMenuOpen] = useState(false);
  const imageInputRef = useRef<HTMLInputElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);

  const pick = (input: HTMLInputElement | null) => {
    setMenuOpen(false);
    input?.click();
  };

  return (
    <div className="relative shrink-0">
      <Button
        type="button"
        variant="ghost"
        size="icon"
        disabled={disabled}
        onClick={() => setMenuOpen((open) => !open)}
        title={title}
        className={`shrink-0 h-[38px] w-[38px] rounded-full text-text-s hover:text-text-p disabled:opacity-40 ${className}`}
      >
        <CirclePlus className="h-[22px] w-[22px]" />
      </Button>
      {menuOpen && !disabled && (
        <>
          <button
            type="button"
            aria-label="关闭附件菜单"
            className="fixed inset-0 z-40 cursor-default"
            onClick={() => setMenuOpen(false)}
          />
          <div className="absolute bottom-full right-0 z-50 mb-2 flex items-center gap-1 rounded-2xl border border-border bg-surface p-2 shadow-lg">
            <button
              type="button"
              onClick={() => pick(imageInputRef.current)}
              className="flex w-16 flex-col items-center gap-1.5 rounded-xl px-2 py-2 text-3xs text-text-s transition hover:bg-input-bg hover:text-text-p"
            >
              <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-input-bg">
                <ImageIcon className="h-5 w-5" />
              </span>
              图片
            </button>
            <button
              type="button"
              onClick={() => pick(fileInputRef.current)}
              className="flex w-16 flex-col items-center gap-1.5 rounded-xl px-2 py-2 text-3xs text-text-s transition hover:bg-input-bg hover:text-text-p"
            >
              <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-input-bg">
                <FileText className="h-5 w-5" />
              </span>
              文件
            </button>
          </div>
        </>
      )}
      <input
        ref={imageInputRef}
        type="file"
        accept="image/*"
        className="hidden"
        disabled={disabled}
        onChange={(event) => {
          const file = event.target.files?.[0];
          event.target.value = '';
          if (file) onFile(file);
        }}
      />
      <input
        ref={fileInputRef}
        type="file"
        className="hidden"
        disabled={disabled}
        onChange={(event) => {
          const file = event.target.files?.[0];
          event.target.value = '';
          if (file) onFile(file);
        }}
      />
    </div>
  );
};

export default FileAttachButton;
