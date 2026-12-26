import React, { memo } from 'react';
import { motion } from 'framer-motion';
import { User, Bot, Phone, Video } from 'lucide-react';
import { Avatar, AvatarImage,AvatarFallback } from '@/components/ui/avatar';
import { Message, getFileMessageMeta } from '../types';
import FileAttachmentView from './FileAttachmentView';

interface MessageBubbleProps {
  message: Message;
  isOwn: boolean;
  senderAvatar?: string;
  showTime?: boolean;
  isGroupEnd?: boolean;
  isLoading?: boolean;
  showReadReceipt?: boolean; // 私聊场景展示"已读"回执
}

const formatTime = (date: Date) => {
  return date.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' });
};

const MessageBubble: React.FC<MessageBubbleProps> = ({
  message,
  isOwn,
  senderAvatar,
  showTime = true,
  isGroupEnd = true,
  isLoading = false,
  showReadReceipt = false,
}) => {
  const isAiMessage = message.fromAi || false;
  const isCallRecord = message.kind === 'call';
  const fileMeta = getFileMessageMeta(message);

  const bubbleRadius = 'rounded-2xl';

  const bubbleColorClass = isCallRecord
    ? 'bg-surface text-text-s border border-border'
    : isOwn
      ? 'bg-sent text-sent-text'
      : isAiMessage
        ? 'bg-recv text-recv-text border border-border/40'
        : 'bg-recv text-recv-text';

  // 组内间距：非组末条消息缩小间距
  const marginClass = isGroupEnd ? 'mb-4' : 'mb-3';

  return (
    <motion.div
      initial={{ opacity: 0, y: 10, scale: 0.98 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      transition={{ duration: 0.3, ease: [0.16, 1, 0.3, 1] }}
      className={`flex w-full ${isOwn ? 'justify-end' : 'justify-start'} ${marginClass}`}
    >
      <div className={`flex max-w-[80%] items-start gap-2 ${isOwn ? 'flex-row-reverse' : 'flex-row'}`}>
        {/* 头像 — 始终显示，与气泡顶部对齐 */}
        <Avatar className="h-10 w-10 shrink-0 ring-1 ring-border/30">
          <AvatarImage src={senderAvatar} />
          <AvatarFallback className="bg-recv text-text-dim">
            {isAiMessage ? <Bot className="h-5 w-5" /> : <User className="h-5 w-5" />}
          </AvatarFallback>
        </Avatar>

        {/* 消息内容 */}
        <div className={`flex flex-col ${isOwn ? 'items-end' : 'items-start'} min-w-0`}>
          {/* 附件不走消息气泡：图片独立圆角缩略图，文件用独立中性卡片 */}
          {fileMeta ? (
            <FileAttachmentView meta={fileMeta} />
          ) : (
            <div
              className={`
                im-bubble relative flex items-center
                ${bubbleColorClass}
                ${bubbleRadius}
              `}
            >
              {isLoading ? (
                <div className="flex items-center gap-1.5 py-1 px-0.5">
                  <span className="h-1.5 w-1.5 animate-typing-dot rounded-full bg-current opacity-40" style={{ animationDelay: '0ms' }} />
                  <span className="h-1.5 w-1.5 animate-typing-dot rounded-full bg-current opacity-40" style={{ animationDelay: '200ms' }} />
                  <span className="h-1.5 w-1.5 animate-typing-dot rounded-full bg-current opacity-40" style={{ animationDelay: '400ms' }} />
                </div>
              ) : isCallRecord ? (
                <span className="flex items-center gap-1.5 px-1 py-0.5 text-xs">
                  {message.meta?.media === 'video' ? <Video className="h-3.5 w-3.5 shrink-0" /> : <Phone className="h-3.5 w-3.5 shrink-0" />}
                  <span>{message.content}</span>
                </span>
              ) : (
                <p className="whitespace-pre-wrap break-words">{message.content}</p>
              )}
            </div>
          )}

          {/* 时间 — 仅组末条显示；私聊时自己的已读消息带"已读"回执 */}
          {showTime && (
            <div className="mt-1 px-1 flex items-center gap-1.5">
              {showReadReceipt && isOwn && message.isRead && (
                <span className="text-3xs text-sent font-medium">已读</span>
              )}
              <span className="text-3xs text-text-dim">{formatTime(new Date(message.timestamp))}</span>
              {message.sendState === 'sending' && (
                <span className="text-3xs text-text-dim">发送中…</span>
              )}
              {message.sendState === 'failed' && (
                <span className="text-3xs text-red-500">发送失败</span>
              )}
            </div>
          )}
        </div>
      </div>
    </motion.div>
  );
};

export default memo(MessageBubble);
