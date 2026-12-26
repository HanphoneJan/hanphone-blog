// 用户类型定义
export interface User {
  id: number;
  username: string;
  nickname: string;
  email: string;
  avatar: string;
  type: string; // "1" for admin, "0" for regular user
  createTime: string;
  updateTime: string;
  password: string;
  lastLoginTime: string;
  loginProvince: string;
  loginCity: string;
  loginLat: number;
  loginLng: number;
  isOnline: boolean;
  lastSeenAt?: number | null; // 最后活跃时间（epoch ms），管理员收件箱展示「最后在线」
}

// 私信通话记录消息的附加信息（meta jsonb）
export interface CallMessageMeta {
  callId: string;
  media: 'audio' | 'video';
  status: string;
  durationSec: number;
}

export interface FileMessageMeta {
  fileId: string;
  name: string;
  size: number;
  mime: string;
  image: boolean;
  width?: number;
  height?: number;
}

// 私信消息类型定义
export interface PrivateMessage {
  id: number;
  senderId: number;
  receiverId: number; // 对于管理员消息，这是用户ID；对于用户消息，这是1000
  content: string;
  timestamp: Date;
  isRead: boolean;
  toAi?: boolean; // 是否发送给AI
  fromAi?: boolean; // 是否来自AI
  kind?: 'text' | 'call' | 'file';
  meta?: CallMessageMeta | FileMessageMeta | Record<string, unknown> | null;
}

export type CallMedia = 'audio' | 'video';

export interface CallUserSummary {
  id: number;
  username: string;
  nickname: string;
  avatar: string;
  type: string;
}

// 公共聊天室消息类型
export interface PublicMessage {
  id: number;
  user_id: number | null;
  nickname: string;
  avatar: string | null;
  content: string;
  from_ai: boolean;
  timestamp: Date;
  kind?: 'text' | 'file';
  meta?: FileMessageMeta | Record<string, unknown> | null;
}

// 聊天附件元数据（chat_files）
export interface ChatFileRecord {
  id: string;
  ownerId: number;
  scope: 'private' | 'public';
  peerId: number | null;
  storageName: string;
  previewName: string | null;
  originalName: string;
  mime: string;
  size: number;
  width: number | null;
  height: number | null;
  isImage: boolean;
  messageScope: 'private' | 'public' | null;
  messageId: number | null;
  createdAt: Date;
}

// JWT载荷定义
export interface JWTPayload {
  userId: string;  // JWT 解码后默认为字符串，使用时需 parseInt
  username: string;
  type: string; // "1" for admin, "0" for regular user
}

// Socket.IO事件类型定义
export interface ServerToClientEvents {
  // 服务器向客户端发送的事件
  message: (message: PrivateMessage) => void;
  /** 发送者消息确认：按 clientTempId 替换本地乐观消息 */
  messageAck: (data: { clientTempId: string; message: PrivateMessage }) => void;
  /** 发送失败（校验、禁言、附件绑定、保存失败等） */
  sendFailed: (data: { clientTempId?: string; scope: 'private' | 'public'; message: string }) => void;
  notification: (message: string) => void;
  userConnected: (user: User) => void;
  userDisconnected: (userId: number) => void;
  userListUpdated: (users: User[]) => void;
  userMessages: (messages: PrivateMessage[]) => void; // 管理员请求的历史消息
  error: (error: string) => void;
  aiStatus: (status: { status: 'thinking' | 'generating' | 'completed' | 'error' | null, message: string }) => void;
  // AI流式传输相关事件
  aiStreamStart: (data: { tempId: string, senderId: number, receiverId: number, fromAi: boolean }) => void;
  aiStreamChunk: (data: { tempId: string, content: string }) => void;
  aiStreamEnd: (data: { tempId: string, content: string }) => void;
  aiStreamError: (data: { tempId: string, error: string }) => void;
  aiMessageComplete: (message: PrivateMessage) => void;
  // 公共聊天室事件
  publicHistory: (messages: PublicMessage[]) => void;
  publicMessageBroadcast: (message: PublicMessage) => void;
  /** 公共聊天室发送者消息确认 */
  publicMessageAck: (data: { clientTempId: string; message: PublicMessage }) => void;
  publicAiStreamStart: (data: { tempId: string; nickname: string; avatar: string | null }) => void;
  publicAiStreamChunk: (data: { tempId: string; content: string }) => void;
  publicAiStreamEnd: (data: { tempId: string; content: string }) => void;
  publicAiStreamError: (data: { tempId: string; error: string }) => void;
  publicOnlineCount: (data: { count: number }) => void;
  messageDeleted: (data: { messageId: number }) => void;
  adminOnlineStatus: (data: { isOnline: boolean }) => void;
  // 已读回执：对方已读你发出的、id <= readUpToMessageId 的消息
  conversationRead: (data: { peerUserId: number; readUpToMessageId: number }) => void;
  // 1:1 通话信令
  'call:ringing': (data: { callId: string; toUserId: number; media: CallMedia; expiresAt: number }) => void;
  'call:incoming': (data: {
    callId: string;
    fromUser: CallUserSummary;
    media: CallMedia;
    expiresAt: number;
  }) => void;
  'call:accepted': (data: { callId: string }) => void;
  'call:offer': (data: { callId: string; sdp: string }) => void;
  'call:answer': (data: { callId: string; sdp: string }) => void;
  'call:ice': (data: { callId: string; candidate: any }) => void;
  'call:rejected': (data: { callId: string }) => void;
  'call:cancelled': (data: { callId: string; reason?: string }) => void;
  'call:ended': (data: { callId: string; reason: string; durationSec: number }) => void;
  'call:busy': (data: { callId?: string }) => void;
  'call:unavailable': (data: { callId: string }) => void;
  'call:timeout': (data: { callId: string }) => void;
  'call:error': (data: { callId?: string; message: string }) => void;
}

export interface ClientToServerEvents {
  // 客户端向服务器发送的事件
  authenticate: (token: string) => void;
  userMessage: (message: string, clientTempId?: string, toAi?: boolean, fileId?: string) => void;
  adminMessage: (userId: number, message: string, clientTempId?: string, fileId?: string) => void;
  aiAdminReply: (userId: number) => void; // 管理员请求AI代回复
  heartbeat: () => void; // 客户端心跳
  requestUserMessages: (userId: number) => void; // 管理员请求用户历史消息
  markConversationRead: (peerUserId: number) => void; // 进入会话标记已读
  // 1:1 通话信令
  'call:invite': (data: { toUserId: number; media: CallMedia }) => void;
  'call:accept': (data: { callId: string }) => void;
  'call:reject': (data: { callId: string }) => void;
  'call:cancel': (data: { callId: string }) => void;
  'call:offer': (data: { callId: string; sdp: string }) => void;
  'call:answer': (data: { callId: string; sdp: string }) => void;
  'call:ice': (data: { callId: string; candidate: any }) => void;
  'call:hangup': (data: { callId: string }) => void;
  // 公共聊天室事件
  publicMessage: (content: string, clientTempId?: string, fileId?: string) => void;
  requestPublicHistory: (data?: { limit?: number }) => void;
  adminDeletePublicMessage: (data: { messageId: number }) => void;
  adminMuteUser: (data: { userId: number; durationMinutes: number }) => void;
  adminUnmuteUser: (data: { userId: number }) => void;
  adminMuteAll: (data: { enabled: boolean }) => void;
  disconnect: () => void;
}