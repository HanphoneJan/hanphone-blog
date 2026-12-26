// 用户类型定义
export interface User {
  id: number;
  username: string;
  nickname: string;
  email: string;
  avatar: string;
  type: string; // "0" for regular user, "1" for admin
  createTime: string;
  lastLoginTime: string;
  isOnline?: boolean;
  lastSeenAt?: number; // 最后活跃时间（epoch ms），管理员收件箱展示「最后在线」
}

// 附件元数据（私信/公共聊天室消息 kind='file' 时 meta）
export interface FileMessageMeta {
  fileId: string;
  name: string;
  size: number;
  mime: string;
  image: boolean;
  width?: number;
  height?: number;
}

export interface UploadedFile {
  fileId: string;
  name: string;
  size: number;
  mime: string;
  image: boolean;
  width?: number;
  height?: number;
}

export interface MessageMeta {
  callId?: string;
  media?: 'audio' | 'video';
  status?: string;
  durationSec?: number;
  fileId?: string;
  name?: string;
  size?: number;
  mime?: string;
  image?: boolean;
  width?: number;
  height?: number;
}

// 消息类型定义
export interface Message {
  id: string;
  senderId: number;
  receiverId: number; // 对于管理员消息，这是用户ID；对于用户消息，这是管理员ID (1000)
  content: string;
  timestamp: Date;
  isRead: boolean;
  toAi?: boolean; // 是否发送给AI
  fromAi?: boolean; // 是否来自AI
  userNickname?: string; // 可选字段，用于管理员界面显示消息来源用户昵称
  tempId?: string; // 临时ID，用于乐观更新
  clientTempId?: string; // 乐观消息与服务端回执匹配用
  sendState?: 'sending' | 'sent' | 'failed';
  kind?: 'text' | 'call' | 'file'; // 通话记录 / 文件消息
  meta?: MessageMeta;
}

export function getFileMessageMeta(msg: Pick<Message, 'kind' | 'meta'>): FileMessageMeta | null {
  if (msg.kind !== 'file' || !msg.meta?.fileId) return null;
  return {
    fileId: msg.meta.fileId,
    name: msg.meta.name || '文件',
    size: msg.meta.size || 0,
    mime: msg.meta.mime || '',
    image: !!msg.meta.image,
    width: msg.meta.width,
    height: msg.meta.height,
  };
}

export type CallMedia = 'audio' | 'video';

export interface CallPeer {
  id: number;
  nickname: string;
  avatar?: string;
}

export interface IceServerConfig {
  urls: string | string[];
  username?: string;
  credential?: string;
}

export interface IceConfigResponse {
  iceServers: IceServerConfig[];
  ttl: number;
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
  meta?: MessageMeta;
  clientTempId?: string;
  sendState?: 'sending' | 'sent' | 'failed';
}

// Socket.IO事件类型定义
export interface ServerToClientEvents {
  // 服务器向客户端发送的事件
  message: (message: Message) => void;
  messageAck: (data: { clientTempId: string; message: Message }) => void;
  sendFailed: (data: { clientTempId?: string; scope: 'private' | 'public'; message: string }) => void;
  notification: (message: string) => void;
  userConnected: (user: User) => void;
  userDisconnected: (userId: number) => void;
  userListUpdated: (users: User[]) => void;
  error: (error: string) => void;
  // AI流式传输相关事件
  aiStreamStart: (data: { tempId: string, senderId: number, receiverId: number, fromAi: boolean }) => void;
  aiStreamChunk: (data: { tempId: string, content: string }) => void;
  aiStreamEnd: (data: { tempId: string, content: string }) => void;
  aiMessageComplete: (message: Message) => void;
  // 已读回执
  conversationRead: (data: { peerUserId: number; readUpToMessageId: number }) => void;
  // 1:1 通话信令
  'call:ringing': (data: { callId: string; toUserId: number; media: CallMedia; expiresAt: number }) => void;
  'call:incoming': (data: { callId: string; fromUser: { id: number; username: string; nickname: string; avatar: string; type: string }; media: CallMedia; expiresAt: number }) => void;
  'call:accepted': (data: { callId: string }) => void;
  'call:offer': (data: { callId: string; sdp: string }) => void;
  'call:answer': (data: { callId: string; sdp: string }) => void;
  'call:ice': (data: { callId: string; candidate: RTCIceCandidateInit }) => void;
  'call:rejected': (data: { callId: string }) => void;
  'call:cancelled': (data: { callId: string; reason?: string }) => void;
  'call:ended': (data: { callId: string; reason: string; durationSec: number }) => void;
  'call:busy': (data: { callId?: string }) => void;
  'call:unavailable': (data: { callId?: string }) => void;
  'call:timeout': (data: { callId?: string }) => void;
  'call:error': (data: { callId?: string; message: string }) => void;
}

export interface ClientToServerEvents {
  // 客户端向服务器发送的事件
  authenticate: (token: string) => void;
  userMessage: (message: string, clientTempId?: string, toAi?: boolean, fileId?: string) => void;
  adminMessage: (userId: number, message: string, clientTempId?: string, fileId?: string) => void;
  publicMessage: (content: string, clientTempId?: string, fileId?: string) => void;
  aiAdminReply: (userId: number) => void;
  heartbeat: () => void;
  markConversationRead: (peerUserId: number) => void; // 进入会话标记已读
  disconnect: () => void;
  // 1:1 通话信令
  'call:invite': (data: { toUserId: number; media: CallMedia }) => void;
  'call:accept': (data: { callId: string }) => void;
  'call:reject': (data: { callId: string }) => void;
  'call:cancel': (data: { callId: string }) => void;
  'call:offer': (data: { callId: string; sdp: string }) => void;
  'call:answer': (data: { callId: string; sdp: string }) => void;
  'call:ice': (data: { callId: string; candidate: RTCIceCandidateInit }) => void;
  'call:hangup': (data: { callId: string }) => void;
}

// 登录响应类型
export interface LoginResponse {
  flag: boolean;
  data?: {
    token: string;
    user: User;
  };
  message?: string;
}

// 聊天上下文类型
export interface ChatContextType {
  user: User | null;
  token: string | null;
  socket: any | null;
  messages: Message[];
  onlineUsers: User[];
  allUsers: User[]; // 所有用户列表（管理员使用）
  unreadCounts: Record<number, number>; // 管理员收件箱未读数：userId → 未读消息数（实时）
  selectedUser: User | null;
  login: (username: string, password: string) => Promise<boolean>;
  logout: () => void;
  sendMessage: (content: string, toAi?: boolean) => void;
  sendAdminMessage: (userId: number, content: string) => void;
  sendFileMessage: (file: UploadedFile) => void;
  sendAdminFileMessage: (userId: number, file: UploadedFile) => void;
  aiAdminReply: (userId: number) => void;
  selectUser: (user: User) => void;
  selectUserById: (userId: number) => Promise<User | null>; // 通过ID选择用户
  loadHistoryMessages: () => void; // 加载历史消息
  setUserFromLogin: (user: User, token: string) => void; // 直接设置用户信息
  loadAllUsersSorted: () => void; // 加载按最新消息时间排序的用户列表（管理员使用）
  markConversationRead: (peerUserId: number) => void; // 进入会话标记已读
  setActivePeer: (userId: number | null) => void; // 管理员当前正在查看的会话用户（决定新消息是否计入未读）
  setChatPageActive: (active: boolean) => void; // 普通用户是否正在聊天页查看会话
}

// 公共聊天上下文类型
export interface PublicChatContextType {
  messages: PublicMessage[];
  onlineCount: number;
  sendPublicMessage: (content: string) => void;
  sendPublicFileMessage: (fileId: string) => void;
  loadPublicHistory: () => void;
}