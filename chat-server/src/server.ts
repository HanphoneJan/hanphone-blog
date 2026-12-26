import express, { Request, Response } from 'express';
import http from 'http';
import cors from 'cors';
import { Server as SocketIOServer } from 'socket.io';
import { AuthService } from './authService.js';
import { PostgresService, ADMIN_ROOM, initializeDatabase } from './postgresService.js';
import { registerPublicRoomHandler } from './publicRoomHandler.js';
import { pushToUser, pushBroadcast, isPushEnabled } from './pushService.js';
import { ServerToClientEvents, ClientToServerEvents } from './types.js';
import publicRoomRoutes from './publicRoomRoutes.js';
import { registerCallHandler } from './callHandler.js';
import { buildIceConfig } from './rtcCredentials.js';
import { authenticateUser } from './authMiddleware.js';
import { registerFileRoutes } from './fileRoutes.js';
import { normalizeClientTempId, recallMessage, rememberMessage } from './clientAck.js';
import {
  bindFileToMessage,
  resolveBindableFile,
  startFileCleanupScheduler,
} from './chatFiles.js';

// Agent Service 配置
const AGENT_SERVICE_URL = process.env.AGENT_SERVICE_URL || 'http://localhost:8001';
const AGENT_TIMEOUT_MS = 60000; // Agent Service 请求超时 60 秒
const INTERNAL_API_KEY = process.env.INTERNAL_API_KEY || ''; // Server 与 Agent Service 通信密钥

// 全局兜底：未捕获的 Promise rejection（防止 async Socket handler 导致进程崩溃）
process.on('unhandledRejection', (reason, promise) => {
  console.error('[UnhandledRejection] 未捕获的 Promise 异常:', reason);
});

// 全局兜底：未捕获的异常 - 记录后优雅退出，由进程管理器重启
process.on('uncaughtException', (err) => {
  console.error('[UncaughtException] 未捕获的异常，进程即将退出:', err);
  // 给日志写入留出时间后退出
  setTimeout(() => process.exit(1), 100);
});

/** 带超时的 fetch */
async function fetchWithTimeout(url: string, options: RequestInit & { timeout?: number } = {}) {
  const { timeout = AGENT_TIMEOUT_MS, ...fetchOptions } = options;
  const controller = new AbortController();
  const id = setTimeout(() => controller.abort(), timeout);
  try {
    const response = await fetch(url, { ...fetchOptions, signal: controller.signal });
    return response;
  } finally {
    clearTimeout(id);
  }
}

// AI回复生成函数 - 调用 Agent Service 微服务（普通返回）
async function generateAiReply(userMessage: string, userId: number, socketId: string, io: SocketIOServer<ClientToServerEvents, ServerToClientEvents>): Promise<string | null> {
  try {
    console.log(`[AI] 用户 ${userId} 请求AI回复: "${userMessage}"`);

    // 1. 立即通知前端AI开始思考
    io.to(socketId).emit('aiStatus', { status: 'thinking', message: 'AI正在思考如何回复...' });

    // 2. 从数据库获取用户信息
    const user = await PostgresService.getUserById(userId);
    if (!user) {
      throw new Error('用户不存在');
    }

    // 3. 调用 Agent Service API，传递用户信息
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    if (INTERNAL_API_KEY) {
      headers['X-Internal-Key'] = INTERNAL_API_KEY;
    }
    const response = await fetchWithTimeout(`${AGENT_SERVICE_URL}/chat/message`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        user_id: userId.toString(),
        conversation_id: `conv_${userId}_${ADMIN_ROOM}`,
        message: userMessage,
        user_info: {
          username: user.username,
          nickname: user.nickname || user.username,
          email: user.email
        }
      })
    });

    if (!response.ok) {
      const errorText = await response.text();
      throw new Error(`Agent Service 返回错误: ${response.status} - ${errorText}`);
    }

    // 4. 通知前端AI正在生成回复
    io.to(socketId).emit('aiStatus', { status: 'generating', message: 'AI正在生成回复...' });

    const result = await response.json();

    // 4. 成功获取回复后，通知前端AI已完成
    io.to(socketId).emit('aiStatus', { status: 'completed', message: 'AI回复已完成' });

    console.log(`[AI] AI成功生成回复给用户 ${userId}: "${result.response}"`);
    if (result.thinking) {
      console.log(`[AI] 思考过程: ${result.thinking}`);
    }
    console.log(`[AI] 记忆统计 - L1工作记忆: ${result.L1_working}, L2短期记忆: ${result.L2_short_term}, L3长期记忆: ${result.L3_long_term}, L4核心记忆: ${result.L4_core}`);

    return result.response;
  } catch (error) {
    console.error('[AI] 生成AI回复失败:', error);
    // 5. 如果发生错误，通知前端
    io.to(socketId).emit('aiStatus', { status: 'error', message: 'AI回复生成失败，请稍后再试' });
    return null;
  }
}

// AI流式回复生成函数 - 使用SSE流式传输
async function generateAiReplyStream(userMessage: string, userId: number, socketId: string, io: SocketIOServer<ClientToServerEvents, ServerToClientEvents>): Promise<string | null> {
  let tempMessageId: string | undefined;

  try {
    console.log(`[AI-Stream] 用户 ${userId} 请求AI流式回复: "${userMessage}"`);

    // 1. 立即通知前端AI开始思考
    io.to(socketId).emit('aiStatus', { status: 'thinking', message: 'AI正在思考如何回复...' });

    // 2. 从数据库获取用户信息
    const user = await PostgresService.getUserById(userId);
    if (!user) {
      throw new Error('用户不存在');
    }

    // 3. 调用 Agent Service 流式API
    const streamHeaders: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    if (INTERNAL_API_KEY) {
      streamHeaders['X-Internal-Key'] = INTERNAL_API_KEY;
    }
    const response = await fetchWithTimeout(`${AGENT_SERVICE_URL}/chat/message/stream`, {
      method: 'POST',
      headers: streamHeaders,
      body: JSON.stringify({
        user_id: userId.toString(),
        conversation_id: `conv_${userId}_${ADMIN_ROOM}`,
        message: userMessage,
        user_info: {
          username: user.username,
          nickname: user.nickname || user.username,
          email: user.email
        }
      })
    });

    if (!response.ok) {
      const errorText = await response.text();
      throw new Error(`Agent Service 返回错误: ${response.status} - ${errorText}`);
    }

    // 4. 通知前端AI正在生成回复
    io.to(socketId).emit('aiStatus', { status: 'generating', message: 'AI正在生成回复...' });

    // 5. 处理SSE流
    const reader = response.body?.getReader();
    const decoder = new TextDecoder();
    let fullResponse = '';
    tempMessageId = `temp_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;

    if (!reader) {
      throw new Error('无法获取响应流');
    }

    // 发送一个空的临时消息，用于流式更新
    io.to(socketId).emit('aiStreamStart', {
      tempId: tempMessageId,
      senderId: 1000,
      receiverId: userId,
      fromAi: true
    });

    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;

        const chunk = decoder.decode(value, { stream: true });
        const lines = chunk.split('\n');

        for (const line of lines) {
          if (line.startsWith('data: ')) {
            const data = line.slice(6);
            if (data === '[DONE]') continue;

            try {
              const parsed = JSON.parse(data);
              // 只转发 content 类型的事件，过滤 thinking_chunk 避免思考内容泄露到输出
              if (parsed.type === 'content' && parsed.content) {
                fullResponse += parsed.content;
                // 发送流式内容片段
                io.to(socketId).emit('aiStreamChunk', {
                  tempId: tempMessageId,
                  content: parsed.content
                });
              }
              if (parsed.done) {
                // 流式传输完成
                console.log(`[AI-Stream] 流式传输完成`);
              }
            } catch (e) {
              console.error('[AI-Stream] 解析SSE数据失败:', e);
            }
          }
        }
      }
    } finally {
      reader.releaseLock();
    }

    // 6. 成功获取回复后，通知前端AI已完成
    io.to(socketId).emit('aiStreamEnd', {
      tempId: tempMessageId,
      content: fullResponse
    });

    io.to(socketId).emit('aiStatus', { status: 'completed', message: 'AI回复已完成' });

    console.log(`[AI-Stream] AI成功生成流式回复给用户 ${userId}: "${fullResponse}"`);

    return fullResponse;
  } catch (error) {
    console.error('[AI-Stream] 生成AI流式回复失败:', error);
    // 通知前端流式传输出错
    if (tempMessageId) {
      io.to(socketId).emit('aiStreamError', { tempId: tempMessageId, error: 'AI回复生成失败' });
    }
    // 7. 如果发生错误，通知前端
    io.to(socketId).emit('aiStatus', { status: 'error', message: 'AI回复生成失败，请稍后再试' });
    return null;
  }
}

// 创建Express应用
const app = express();
const server = http.createServer(app);

// 配置CORS
const rawOrigins = process.env.ALLOWED_ORIGINS?.split(',').map(o => o.trim()) || ['http://localhost:4010', 'http://localhost:4011'];
const allowedOrigins = rawOrigins.filter(o => o !== '*');
if (rawOrigins.includes('*')) {
  console.warn('[CORS] 警告: ALLOWED_ORIGINS 包含通配符 *，但 credentials=true 不允许使用 *，已自动移除');
}
const corsOptions = {
  origin: allowedOrigins,
  methods: ['GET', 'POST'],
  credentials: true
};

app.use(cors(corsOptions));
app.use(express.json());

app.use(publicRoomRoutes);
registerFileRoutes(app);

// 健康检查端点（用于 Docker 健康检查）
app.get('/health', (req: Request, res: Response) => {
  res.json({ status: 'healthy', service: 'hanphone-server', timestamp: new Date().toISOString() });
});

// 1:1 通话 ICE 配置（含按用户签发的短时效 TURN 凭证）
app.get('/chat-api/api/rtc/ice', authenticateUser, (req: Request, res: Response) => {
  try {
    const user = (req as any).user;
    res.json(buildIceConfig(Number(user.id)));
  } catch (error) {
    console.error('[RTC] 生成 ICE 配置失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// [调试日志] 添加一个中间件来打印所有传入的HTTP请求
app.use((req, res, next) => {
  console.log(`[HTTP Request] ${req.method} ${req.url}`);
  next();
});

// 创建Socket.IO服务器
const io = new SocketIOServer<ClientToServerEvents, ServerToClientEvents>(server, {
  cors: corsOptions,
  // 明确指定path，虽然是默认值，但写出来更清晰
  path: '/chat-api/socket.io' 
});

// [调试日志] 打印Socket.IO配置
console.log('[Socket.IO] Socket.IO server configured with path:', io.path());

// 1:1 语音/视频通话信令
registerCallHandler(io);

// 中间件：验证管理员权限
function requireAdmin(req: Request, res: Response, next: Function) {
  const user = (req as any).user;
  if (user.type !== '1') {
    return res.status(403).json({ success: false, message: '权限不足' });
  }
  next();
}

// 中间件：验证普通用户权限
function requireRegularUser(req: Request, res: Response, next: Function) {
  const user = (req as any).user;
  if (user.type !== '0') {
    return res.status(403).json({ success: false, message: '权限不足' });
  }
  next();
}

// 获取在线用户列表（管理员专用）
app.get('/chat-api/api/users', authenticateUser, requireAdmin, async (req: Request, res: Response) => {
  try {
    const onlineUsers = await PostgresService.getOnlineUsers();
    res.json({ success: true, users: onlineUsers });
  } catch (error) {
    console.error('获取在线用户列表失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 获取所有用户列表（管理员专用）
app.get('/chat-api/api/users/all', authenticateUser, requireAdmin, async (req: Request, res: Response) => {
  try {
    const allUsers = await PostgresService.getAllUsers();
    res.json({ success: true, users: enrichPresence(allUsers) });
  } catch (error) {
    console.error('获取所有用户列表失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 获取所有用户列表并按最新消息时间排序（管理员专用）
app.get('/chat-api/api/users/sorted', authenticateUser, requireAdmin, async (req: Request, res: Response) => {
  try {
    const usersWithLatestMessage = await PostgresService.getAllUsersWithLatestMessage();
    res.json({ success: true, users: enrichPresence(usersWithLatestMessage) });
  } catch (error) {
    console.error('获取排序用户列表失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 管理员收件箱未读数：每个用户发给管理员且未读的消息数
app.get('/chat-api/api/users/unread', authenticateUser, requireAdmin, async (req: Request, res: Response) => {
  try {
    const unread = await PostgresService.getUnreadCountsForAdmin();
    res.json({ success: true, unread });
  } catch (error) {
    console.error('获取未读数列表失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 获取与管理员的聊天记录（普通用户使用）
app.get('/chat-api/api/messages/admin', authenticateUser, requireRegularUser, async (req: Request, res: Response) => {
  try {
    const user = (req as any).user;
    // 可选 ?limit=（1~500，默认 200），只返回最近 N 条
    const limitRaw = parseInt(String(req.query.limit ?? ''), 10);
    const limit = Number.isFinite(limitRaw) ? Math.min(Math.max(limitRaw, 1), 500) : 200;
    const messages = await PostgresService.getMessagesForUser(user.id, limit);
    res.json({ success: true, messages });
  } catch (error) {
    console.error('获取聊天记录失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 获取与特定用户的聊天记录（管理员使用）
app.get('/chat-api/api/messages/:userId', authenticateUser, requireAdmin, async (req: Request, res: Response) => {
  const { userId } = req.params;
  const userIdNum = parseInt(userId, 10);
  if (isNaN(userIdNum)) {
    return res.status(400).json({ success: false, message: '无效的用户ID' });
  }

  try {
    // 可选 ?limit=（1~500，默认 200），只返回最近 N 条
    const limitRaw = parseInt(String(req.query.limit ?? ''), 10);
    const limit = Number.isFinite(limitRaw) ? Math.min(Math.max(limitRaw, 1), 500) : 200;
    const messages = await PostgresService.getAdminUserMessages(userIdNum, limit);
    res.json({ success: true, messages });
  } catch (error) {
    console.error('获取聊天记录失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 获取管理员用户信息（userId=1000）
app.get('/chat-api/api/user/admin', authenticateUser, async (req: Request, res: Response) => {
  try {
    const adminUser = await PostgresService.getUserById(1000);
    if (!adminUser) {
      return res.status(404).json({ success: false, message: '管理员用户不存在' });
    }
    
    // 返回管理员信息（排除密码）
    res.json({ 
      success: true, 
      user: {
        id: adminUser.id,
        username: adminUser.username,
        nickname: adminUser.nickname,
        email: adminUser.email,
        avatar: adminUser.avatar,
        type: adminUser.type,
        isOnline: adminUser.isOnline
      }
    });
  } catch (error) {
    console.error('获取管理员信息失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// ===== FCM 设备令牌 =====
// 可选鉴权：带有效 Bearer 时把 token 关联到该用户（可收私信推送）；匿名上报也可（仅收热点等广播推送）
async function optionalUserId(req: Request): Promise<number | null> {
  const token = req.headers.authorization?.replace('Bearer ', '');
  if (!token) return null;
  const payload = await AuthService.verifyTokenStrict(token);
  if (!payload) return null;
  const userId = parseInt(payload.userId, 10);
  return isNaN(userId) ? null : userId;
}

app.post('/chat-api/api/devices', async (req: Request, res: Response) => {
  try {
    const token = typeof req.body?.token === 'string' ? req.body.token.trim() : '';
    const platform = typeof req.body?.platform === 'string' ? req.body.platform : 'android';
    if (!token) {
      return res.status(400).json({ success: false, message: '缺少设备 token' });
    }
    const userId = await optionalUserId(req);
    await PostgresService.upsertDeviceToken(token, userId, platform);
    res.json({ success: true });
  } catch (error) {
    console.error('上报设备 token 失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

app.post('/chat-api/api/devices/remove', async (req: Request, res: Response) => {
  try {
    const token = typeof req.body?.token === 'string' ? req.body.token.trim() : '';
    if (!token) {
      return res.status(400).json({ success: false, message: '缺少设备 token' });
    }
    await PostgresService.deleteDeviceToken(token);
    res.json({ success: true });
  } catch (error) {
    console.error('删除设备 token 失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// 内部接口：广播推送（blog 后端热点采集完成后调用）。
// 密钥用 chat↔blog 的共享密钥（chat-server 的 BLOG_INTERNAL_KEY == blog 的 INTERNAL_API_KEY）。
app.post('/chat-api/internal/push', async (req: Request, res: Response) => {
  const expected = process.env.BLOG_INTERNAL_KEY || process.env.INTERNAL_API_KEY || '';
  const key = req.headers['x-internal-key'];
  if (!expected || key !== expected) {
    return res.status(401).json({ success: false, message: '无效的内部密钥' });
  }
  try {
    if (!isPushEnabled()) {
      return res.json({ success: true, skipped: true, message: '未配置 FCM 凭证' });
    }
    const title = typeof req.body?.title === 'string' ? req.body.title : '热点已更新';
    const body = typeof req.body?.body === 'string' ? req.body.body : '';
    pushBroadcast({ title, body, data: { type: 'hot' } })
      .catch((e) => console.error('[FCM] 广播推送失败:', e));
    res.json({ success: true });
  } catch (error) {
    console.error('内部广播推送失败:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
});

// ========== 在线状态追踪 ==========
// 记录每个已认证 socket 的最后心跳时间
const heartbeatMap = new Map<string, number>();
// 记录所有已认证的在线 userId（多设备可同时在线；下线宽限期内的用户也保留在集合中）
const onlineUserIdSet = new Set<number>();
// 用户最后活跃时间（连接/心跳），用于「最后在线」展示（对齐 Telegram last_seen 语义）
const lastSeenAt = new Map<number, number>();
// 下线宽限期定时器：最后一个连接断开后延迟 OFFLINE_GRACE_MS 才真正下线（避免移动端弱网闪断）
const offlineGraceTimers = new Map<number, NodeJS.Timeout>();
const OFFLINE_GRACE_MS = 60_000; // 60s：与心跳超时一致，期间重连接取消下线

/** 用户当前是否有活跃 socket（在线则私信走 socket 通知，不发 FCM，避免重复） */
function isUserOnline(userId: number): boolean {
  return onlineUserIdSet.has(userId);
}

/** 附带在线状态与最后活跃时间（以 chat-server 内存态为权威，blog 落库仅作投影） */
function enrichPresence<T extends { id: number }>(users: T[]): (T & { isOnline: boolean; lastSeenAt: number | null })[] {
  return users.map(u => ({
    ...u,
    isOnline: onlineUserIdSet.has(u.id),
    lastSeenAt: lastSeenAt.get(u.id) ?? null,
  }));
}

// 注册公共聊天室事件处理
registerPublicRoomHandler(io);

// Socket.IO连接处理
io.on('connection', (socket) => {
  console.log(`[Socket.IO] 新的连接尝试: ${socket.id} from ${socket.handshake.address}`);

  // 认证超时：10秒内必须完成认证，否则断开连接
  const authTimeout = setTimeout(() => {
    if (!socket.data.user) {
      console.log(`[Socket.IO] 用户 ${socket.id} 认证超时，断开连接`);
      socket.emit('notification', '认证超时，请重新连接');
      socket.disconnect(true);
    }
  }, 10000);

  // 用户认证
  socket.on('authenticate', async (token: string) => {
    // 防止并发认证请求导致竞态
    if (socket.data.authenticating) {
      console.log(`[Socket.IO:authenticate] 用户 ${socket.id} 认证正在进行中，忽略重复请求`);
      return;
    }
    socket.data.authenticating = true;

    console.log(`[Socket.IO:authenticate] 用户 ${socket.id} 尝试认证...`);
    try {
      // 清理之前的认证状态（防止重复认证导致房间泄漏）
      if (socket.data.user) {
        const prevUser = socket.data.user;
        socket.leave(prevUser.id.toString());
        socket.leave(ADMIN_ROOM.toString());
        await PostgresService.setUserOnlineStatus(prevUser.id, false);
        delete socket.data.user;
        console.log(`[Socket.IO:authenticate] 清理用户 ${socket.id} 之前的认证状态`);
      }

      const payload = await AuthService.verifyTokenStrict(token);
      if (!payload) {
        console.log(`[Socket.IO:authenticate] 用户 ${socket.id} 认证失败: 无效的令牌`);
        socket.emit('notification', '认证失败，无效的令牌');
        return;
      }
      
      // 从数据库获取用户信息
      const userId = parseInt(payload.userId, 10);
      if (isNaN(userId)) {
        console.log(`[Socket.IO:authenticate] 用户 ${socket.id} 认证失败: 无效的用户ID`);
        socket.emit('notification', '认证失败，无效的用户ID');
        return;
      }
      const user = await PostgresService.getUserById(userId);
      if (!user) {
        console.log(`[Socket.IO:authenticate] 用户 ${socket.id} 认证失败: 用户不存在 (ID: ${payload.userId})`);
        socket.emit('notification', '用户不存在');
        return;
      }
      
      // 存储用户信息到socket
      socket.data.user = user;
      // 认证成功立即记录心跳：后续 setUserOnlineStatus 要走 blog API，
      // 若在此 await 期间 30s 心跳巡检触发，不能把刚认证的连接当成「从未心跳」踢掉。
      heartbeatMap.set(socket.id, Date.now());
      // 认证成功，清除认证超时定时器
      clearTimeout(authTimeout);
      console.log(`[Socket.IO:authenticate] 用户 ${socket.id} 认证成功: ${user.username} (ID: ${user.id})`);
      
      // 设置用户在线状态
      await PostgresService.setUserOnlineStatus(user.id, true);

      // 记录到在线追踪集合（多设备可同时在线：同一 userId 可持有多个 socket，均保留在线）
      const wasOnline = onlineUserIdSet.has(user.id);
      onlineUserIdSet.add(user.id);
      heartbeatMap.set(socket.id, Date.now());
      lastSeenAt.set(user.id, Date.now());

      // 若该用户正处于下线宽限期（最后一个连接刚断开后重连），取消延迟下线
      const pendingOffline = offlineGraceTimers.get(user.id);
      if (pendingOffline) {
        clearTimeout(pendingOffline);
        offlineGraceTimers.delete(user.id);
        console.log(`[Socket.IO:authenticate] 用户 ${user.username} (ID: ${user.id}) 在下线宽限期内重连，取消下线`);
      }

      // 根据用户类型加入不同房间
      if (user.type === '0') {
        // 普通用户加入自己的房间
        socket.join(user.id.toString());
        console.log(`[Socket.IO:Room] 用户 ${user.username} (ID: ${user.id}) 加入个人房间: ${user.id}`);
      } else if (user.type === '1') {
        // 管理员加入管理员房间
        socket.join(ADMIN_ROOM.toString());
        console.log(`[Socket.IO:Room] 管理员 ${user.username} (ID: ${user.id}) 加入管理员房间: ${ADMIN_ROOM}`);

        // 获取所有在线用户并发送给管理员
        const onlineUsers = await PostgresService.getOnlineUsers();
        socket.emit('userListUpdated', onlineUsers);

        // 广播管理员上线给所有普通用户
        io.emit('adminOnlineStatus', { isOnline: true });
      }
      
      // 广播用户上线通知（仅首次连接广播，多设备同开时不重复打扰管理员）
      if (user.type === '0' && !wasOnline) {
        io.to(ADMIN_ROOM.toString()).emit('userConnected', user);
        console.log(`[Socket.IO:Event] 广播用户上线通知: ${user.username}`);
      }
      
      // 发送认证成功通知
      socket.emit('notification', '认证成功，已连接到聊天服务器');
    } catch (error) {
      console.error(`[Socket.IO:authenticate] 用户 ${socket.id} 认证过程中发生错误:`, error);
      socket.emit('notification', '认证过程中发生错误');
    } finally {
      socket.data.authenticating = false;
    }
  });

  // 客户端心跳
  socket.on('heartbeat', () => {
    heartbeatMap.set(socket.id, Date.now());
    const user = socket.data.user;
    if (user) lastSeenAt.set(user.id, Date.now());
  });

  // 处理用户消息
  socket.on('userMessage', async (messageContent: string, rawClientTempId?: string, toAi: boolean = false, fileId?: string) => {
    // 强制转换为布尔值，防止客户端传入非布尔值
    toAi = toAi === true;
    const clientTempId = normalizeClientTempId(rawClientTempId);
    const fail = (message: string) => {
      socket.emit('sendFailed', { clientTempId: clientTempId ?? undefined, scope: 'private', message });
      socket.emit('notification', message);
    };
    const user = socket.data.user;
    const normalizedFileId = typeof fileId === 'string' && fileId.trim() ? fileId.trim() : null;
    console.log(`[Socket.IO:userMessage] 收到来自 ${user?.username || '未知用户'} (ID: ${user?.id || 'N/A'}) 的消息: "${messageContent}" (AI模式: ${toAi}, 附件: ${normalizedFileId || '无'}, clientTempId: ${clientTempId || '无'})`);

    if (!user || user.type !== '0') {
      console.log(`[Socket.IO:userMessage] 消息被拒绝: 发送者不是普通用户`);
      fail('只有普通用户可以发送此类型的消息');
      return;
    }

    // 非 AI 消息的幂等去重：同一 clientTempId 重试直接重发回执
    const ownerKey = `private:${user.id}`;
    if (!toAi && clientTempId) {
      const existing = recallMessage(ownerKey, clientTempId) as Awaited<ReturnType<typeof PostgresService.saveMessage>> | null;
      if (existing) {
        socket.emit('messageAck', { clientTempId, message: existing });
        return;
      }
    }

    let content = typeof messageContent === 'string' ? messageContent : '';
    let attachment: Awaited<ReturnType<typeof resolveBindableFile>> | null = null;

    try {
      if (normalizedFileId) {
        if (toAi) {
          fail('AI 模式暂不支持发送文件');
          return;
        }
        const resolved = await resolveBindableFile(normalizedFileId, user.id, 'private');
        if ('error' in resolved) {
          fail(resolved.error);
          return;
        }
        attachment = resolved;
        content = resolved.placeholder;
      } else {
        // 消息基础校验
        if (!content || typeof content !== 'string' || content.trim().length === 0) {
          fail('消息内容不能为空');
          return;
        }
        if (content.length > 10000) {
          fail('消息长度超过限制（最大10000字符）');
          return;
        }
      }

      // 构建消息对象
      const now = new Date();
      const userMessage = {
        id: 0,
        senderId: user.id,
        receiverId: ADMIN_ROOM,
        content,
        isRead: false,
        toAi,
        timestamp: now
      };

      if (toAi) {
        // AI模式：由Agent Service负责消息持久化，server只负责实时分发
        console.log(`[Socket.IO] AI模式消息，持久化由Agent Service处理`);

        // 发送消息给所有在线管理员；发送者收确认回执
        io.to(ADMIN_ROOM.toString()).emit('message', userMessage);
        socket.emit('messageAck', { clientTempId: clientTempId ?? '', message: userMessage });

        try {
          // 调用AI流式生成回复函数
          const aiReply = await generateAiReplyStream(content, user.id, socket.id, io);

          if (aiReply) {
            // AI回复已由Agent Service持久化，server只负责分发
            const aiMessage = {
              id: 0,
              senderId: 1000,
              receiverId: user.id,
              content: aiReply,
              isRead: false,
              fromAi: true,
              timestamp: new Date()
            };

            // 发送完整AI回复给用户
            socket.emit('aiMessageComplete', aiMessage);
            io.to(ADMIN_ROOM.toString()).emit('message', aiMessage);

            console.log(`[Socket.IO:userMessage] AI回复已发送给用户 ${user.username}`);
          } else {
            console.log(`[Socket.IO:userMessage] AI回复生成失败，通知用户`);
            socket.emit('notification', 'AI暂时无法回复，请稍后再试');
          }
        } catch (error) {
          console.error('[Socket.IO:userMessage] AI生成回复失败:', error);
          socket.emit('notification', 'AI回复生成失败，请稍后再试');
        }
      } else {
        // 非AI模式：server负责消息持久化
        const message = await PostgresService.saveMessage({
          senderId: user.id,
          receiverId: ADMIN_ROOM,
          content,
          isRead: false,
          toAi,
          kind: attachment ? 'file' : 'text',
          meta: attachment ? attachment.meta : undefined,
        });

        if (attachment) {
          const bound = await bindFileToMessage({
            attachment,
            messageScope: 'private',
            messageId: message.id,
            peerId: ADMIN_ROOM,
          });
          if (!bound) {
            await PostgresService.deleteMessageById(message.id);
            fail('附件已被使用，请重新发送');
            return;
          }
        }

        console.log(`[DB] 消息已保存到数据库，ID: ${message.id}`);

        if (clientTempId) rememberMessage(ownerKey, clientTempId, message);
        io.to(ADMIN_ROOM.toString()).emit('message', message);
        socket.emit('messageAck', { clientTempId: clientTempId ?? '', message });

        // 管理员离线才推 FCM（在线由 socket 通知；App 内已按在线态去重）
        if (!isUserOnline(ADMIN_ROOM)) {
          pushToUser(ADMIN_ROOM, {
            title: user.nickname || user.username || '新私信',
            body: content,
            data: { type: 'private', peerUserId: String(user.id) },
          }).catch((e) => console.error('[FCM] 私信推送失败:', e));
        }
      }
    } catch (error) {
      console.error('[Socket.IO:userMessage] 保存消息失败:', error);
      fail('消息发送失败');
    }
  });
  
  // 处理管理员消息
  socket.on('adminMessage', async (userId: number, messageContent: string, rawClientTempId?: string, fileId?: string) => {
    const admin = socket.data.user;
    const clientTempId = normalizeClientTempId(rawClientTempId);
    const fail = (message: string) => {
      socket.emit('sendFailed', { clientTempId: clientTempId ?? undefined, scope: 'private', message });
      socket.emit('notification', message);
    };
    const normalizedFileId = typeof fileId === 'string' && fileId.trim() ? fileId.trim() : null;
    console.log(`[Socket.IO:adminMessage] 收到来自管理员 ${admin?.username || '未知用户'} (ID: ${admin?.id || 'N/A'}) 发送给用户 ${userId} 的消息: "${messageContent}" (附件: ${normalizedFileId || '无'}, clientTempId: ${clientTempId || '无'})`);

    if (!admin || admin.type !== '1') {
      console.log(`[Socket.IO:adminMessage] 消息被拒绝: 发送者不是管理员`);
      fail('只有管理员可以发送此类型的消息');
      return;
    }

    // userId 校验
    if (!Number.isInteger(userId) || userId <= 0) {
      console.log(`[Socket.IO:adminMessage] 消息被拒绝: 无效的目标用户ID ${userId}`);
      fail('无效的目标用户ID');
      return;
    }

    const ownerKey = `admin:${admin.id}:${userId}`;
    if (clientTempId) {
      const existing = recallMessage(ownerKey, clientTempId) as Awaited<ReturnType<typeof PostgresService.saveMessage>> | null;
      if (existing) {
        socket.emit('messageAck', { clientTempId, message: existing });
        return;
      }
    }

    let content = typeof messageContent === 'string' ? messageContent : '';
    let attachment: Awaited<ReturnType<typeof resolveBindableFile>> | null = null;

    try {
      if (normalizedFileId) {
        const resolved = await resolveBindableFile(normalizedFileId, admin.id, 'private');
        if ('error' in resolved) {
          fail(resolved.error);
          return;
        }
        attachment = resolved;
        content = resolved.placeholder;
      } else {
        // 消息基础校验
        if (!content || typeof content !== 'string' || content.trim().length === 0) {
          fail('消息内容不能为空');
          return;
        }
        if (content.length > 10000) {
          fail('消息长度超过限制（最大10000字符）');
          return;
        }
      }

      // 检查目标用户是否存在
      const targetUser = await PostgresService.getUserById(userId);
      if (!targetUser) {
        fail('目标用户不存在');
        return;
      }

      // 保存消息：管理员给自己（userId === admin.id，即自聊）时发送者即接收者，直接标记已读
      const selfChat = admin.id === userId;
      const message = await PostgresService.saveMessage({
        senderId: admin.id,
        receiverId: userId,
        content,
        isRead: selfChat,
        kind: attachment ? 'file' : 'text',
        meta: attachment ? attachment.meta : undefined,
      });

      if (attachment) {
        const bound = await bindFileToMessage({
          attachment,
          messageScope: 'private',
          messageId: message.id,
          peerId: userId,
        });
        if (!bound) {
          await PostgresService.deleteMessageById(message.id);
          fail('附件已被使用，请重新发送');
          return;
        }
      }

      console.log(`[DB] 管理员消息已保存到数据库，ID: ${message.id}`);

      if (clientTempId) rememberMessage(ownerKey, clientTempId, message);
      // 发送给目标用户的其他设备（自聊时 sender 自身也在该房间，排除发送 socket）
      io.to(userId.toString()).except(socket.id).emit('message', message);
      // 发送者只收回执，不再收到重复消息
      socket.emit('messageAck', { clientTempId: clientTempId ?? '', message });

      // 目标用户离线才推 FCM（在线由 socket 通知）
      if (!isUserOnline(userId)) {
        pushToUser(userId, {
          title: admin.nickname || admin.username || '博主',
          body: content,
          data: { type: 'private', peerUserId: String(admin.id) },
        }).catch((e) => console.error('[FCM] 私信推送失败:', e));
      }

      console.log(`[Socket.IO:adminMessage] 管理员消息已发送给用户 ${userId}`);
    } catch (error) {
      console.error('[Socket.IO:adminMessage] 保存消息失败:', error);
      fail('消息发送失败');
    }
  });

  // AI代管理员回复
  socket.on('aiAdminReply', async (userId: number) => {
    const admin = socket.data.user;
    console.log(`[Socket.IO:aiAdminReply] 管理员 ${admin?.username || '未知用户'} (ID: ${admin?.id || 'N/A'}) 请求AI代回复用户 ${userId}`);

    if (!admin || admin.type !== '1') {
      socket.emit('notification', '只有管理员可以使用AI回复');
      return;
    }

    try {
      // 获取最近对话历史作为上下文
      const messages = await PostgresService.getMessagesBetweenUsers(admin.id, userId);
      const recentMessages = messages.slice(-10);

      if (recentMessages.length === 0) {
        socket.emit('notification', '没有对话历史可供AI参考');
        return;
      }

      // 构建对话上下文
      const contextParts = recentMessages.map(msg => {
        const role = msg.senderId === admin.id ? '管理员' : '用户';
        return `${role}: ${msg.content}`;
      });

      const prompt = `以下是管理员和用户的对话历史。请以管理员的身份，帮管理员草拟一条简洁的回复给用户。只返回回复内容，不要加任何前缀或解释。\n\n对话历史：\n${contextParts.join('\n')}\n\n管理员回复：`;

      // 调用AI生成回复
      const aiReply = await generateAiReply(prompt, admin.id, socket.id, io);

      if (aiReply && aiReply.trim()) {
        // 保存AI回复为管理员消息
        const message = await PostgresService.saveMessage({
          senderId: admin.id,
          receiverId: userId,
          content: aiReply.trim(),
          isRead: admin.id === userId
        });

        console.log(`[Socket.IO:aiAdminReply] AI回复已保存，ID: ${message.id}`);

        // 发送给用户
        io.to(userId.toString()).emit('message', message);
        // 发送给管理员自己；自聊时管理员就在 target room 里，避免同一 socket 收到两份
        if (admin.id !== userId) {
          socket.emit('message', message);
        }
      } else {
        socket.emit('notification', 'AI未能生成回复');
      }
    } catch (error) {
      console.error('[Socket.IO:aiAdminReply] AI回复失败:', error);
      socket.emit('notification', 'AI回复生成失败，请稍后再试');
    }
  });

  // 管理员请求用户的历史消息
  socket.on('requestUserMessages', async (userId: number) => {
    const admin = socket.data.user;
    console.log(`[Socket.IO:requestUserMessages] 管理员 ${admin?.username || '未知用户'} (ID: ${admin?.id || 'N/A'}) 请求用户 ${userId} 的历史消息`);

    if (!admin || admin.type !== '1') {
      console.log(`[Socket.IO:requestUserMessages] 请求被拒绝: 请求者不是管理员`);
      socket.emit('notification', '只有管理员可以请求用户消息');
      return;
    }

    // userId 校验
    if (!Number.isInteger(userId) || userId <= 0) {
      console.log(`[Socket.IO:requestUserMessages] 请求被拒绝: 无效的用户ID ${userId}`);
      socket.emit('notification', '无效的用户ID');
      return;
    }

    try {
      // 查询用户与管理员的历史消息
      const messages = await PostgresService.getAdminUserMessages(userId);
      
      // 发送历史消息给管理员
      socket.emit('userMessages', messages);
      console.log(`[Socket.IO:requestUserMessages] 已发送用户 ${userId} 的 ${messages.length} 条历史消息给管理员`);
    } catch (error) {
      console.error('[Socket.IO:requestUserMessages] 获取历史消息失败:', error);
      socket.emit('notification', '获取历史消息失败');
    }
  });

  // 已读回执：进入会话即标记「对方发给本人」的消息已读，并广播给对方
  // 向后兼容：旧客户端不会 emit 本事件；服务端也只在收到本事件后才广播 conversationRead
  socket.on('markConversationRead', async (peerUserId: number) => {
    const user = socket.data.user;
    if (!user) return;
    if (!Number.isInteger(peerUserId) || peerUserId <= 0) {
      socket.emit('notification', '无效的用户ID');
      return;
    }
    try {
      const peer = await PostgresService.getUserById(peerUserId);
      if (!peer) {
        socket.emit('notification', '目标用户不存在');
        return;
      }
      const readUpTo = await PostgresService.markMessagesAsRead(user.id, peerUserId);
      if (readUpTo > 0) {
        // 通知对方（peer）：你发出的、id <= readUpToMessageId 的消息已被读
        const peerRoom = peer.type === '1' ? ADMIN_ROOM.toString() : peerUserId.toString();
        io.to(peerRoom).emit('conversationRead', {
          peerUserId: user.id,
          readUpToMessageId: readUpTo,
        });
        console.log(`[Socket.IO:markConversationRead] 用户 ${user.id} 已读与 ${peerUserId} 的会话（读到 ${readUpTo}），已通知 ${peerRoom}`);
      }
    } catch (error) {
      console.error('[Socket.IO:markConversationRead] 标记已读失败:', error);
      socket.emit('notification', '标记已读失败');
    }
  });
  
  // 用户断开连接
  socket.on('disconnect', async (reason) => {
    clearTimeout(authTimeout); // 清理认证超时定时器
    const user = socket.data.user;
    console.log(`[Socket.IO:disconnect] 用户 ${socket.id} 已断开连接. 原因: ${reason}`);

    // 清理心跳追踪
    heartbeatMap.delete(socket.id);

    if (user) {
      // 检查该用户是否还有其他活跃连接
      const allSockets = await io.fetchSockets();
      const otherSocketOfSameUser = allSockets.find(
        s => s.id !== socket.id && s.data.user?.id === user.id
      );
      if (otherSocketOfSameUser) {
        console.log(`[Socket.IO:disconnect] 用户 ${user.username} (ID: ${user.id}) 有其他活跃连接，保持在线状态`);
        lastSeenAt.set(user.id, Date.now());
        return;
      }

      // 最后一个连接断开：进入下线宽限期（对齐 Telegram/QQ 的软在线，移动端弱网重连不闪断）。
      // 宽限期内用户若重连（authenticate）会取消定时器，状态保持不变；宽限期结束仍无连接才真正下线。
      const existingTimer = offlineGraceTimers.get(user.id);
      if (existingTimer) clearTimeout(existingTimer);
      offlineGraceTimers.set(user.id, setTimeout(async () => {
        offlineGraceTimers.delete(user.id);
        // 宽限期结束：用户仍未重连 → 真正下线
        onlineUserIdSet.delete(user.id);
        try {
          PostgresService.setUserOnlineStatus(user.id, false).then(() => {
            console.log(`[DB] 用户 ${user.username} (ID: ${user.id}) 状态已设置为离线`);
          }).catch(err => console.error('[DB] 设置离线状态失败:', err));

          // 通知管理员用户已离线
          if (user.type === '0') {
            io.to(ADMIN_ROOM.toString()).emit('userDisconnected', user.id);
            console.log(`[Socket.IO:Event] 广播用户离线通知: ${user.username}`);
          }

          // 如果是管理员断开连接，更新用户列表给其他管理员
          if (user.type === '1') {
            const onlineUsers = await PostgresService.getOnlineUsers();
            io.to(ADMIN_ROOM.toString()).emit('userListUpdated', onlineUsers);
            // 广播管理员离线给所有普通用户
            io.emit('adminOnlineStatus', { isOnline: false });
            console.log(`[Socket.IO:Event] 管理员离线，已更新在线用户列表`);
          }
        } catch (error) {
          console.error(`[Socket.IO:disconnect] 设置用户离线状态失败:`, error);
        }
        console.log(`[Socket.IO:disconnect] 用户 ${user.username} (ID: ${user.id}) 下线宽限期结束，已离线`);
      }, OFFLINE_GRACE_MS));

      console.log(`[Socket.IO:disconnect] 用户 ${user.username} (ID: ${user.id}) 已断开连接，进入 ${OFFLINE_GRACE_MS / 1000}s 下线宽限期`);
    } else {
      console.log(`[Socket.IO:disconnect] 未认证用户 ${socket.id} 已断开连接`);
    }
  });
});

// ========== 心跳巡检：每30s检查僵死连接 ==========
const HEARTBEAT_TIMEOUT_MS = 60000; // 60s 无心跳视为僵死
setInterval(async () => {
  const now = Date.now();
  const allSockets = await io.fetchSockets();
  for (const s of allSockets) {
    if (!s.data.user) continue; // 跳过未认证的 socket
    const lastBeat = heartbeatMap.get(s.id);
    if (!lastBeat || now - lastBeat > HEARTBEAT_TIMEOUT_MS) {
      console.log(`[Heartbeat] 用户 ${s.data.user.username} (ID: ${s.data.user.id}) 心跳超时 (${lastBeat ? Math.round((now - lastBeat) / 1000) : '从未'}秒)，强制断开 socket ${s.id}`);
      s.disconnect(true);
    }
  }
}, 30000);

// ========== 僵死状态清理：每5分钟对账 Blog Server 在线列表 ==========
setInterval(async () => {
  try {
    const blogOnlineUsers = await PostgresService.getOnlineUsers();
    const blogOnlineIds = new Set(blogOnlineUsers.map(u => u.id));
    for (const u of blogOnlineUsers) {
      if (!onlineUserIdSet.has(u.id)) {
        console.log(`[StaleCleanup] 用户 ${u.username} (ID: ${u.id}) 在 Blog 中为在线但无活跃连接，修正为离线`);
        await PostgresService.setUserOnlineStatus(u.id, false);
      }
    }
    // 反向兜底：chat 侧有活跃连接但 Blog 在线标记缺失（如认证时 Blog API 瞬时失败），补写在线
    for (const userId of onlineUserIdSet) {
      if (!blogOnlineIds.has(userId)) {
        console.log(`[StaleCleanup] 用户 (ID: ${userId}) 有活跃连接但 Blog 在线标记缺失，补写在线`);
        await PostgresService.setUserOnlineStatus(userId, true);
      }
    }
  } catch (error) {
    console.error('[StaleCleanup] 对账任务执行失败:', error);
  }
}, 5 * 60 * 1000);

// 启动服务器
const PORT = process.env.PORT || 4010;
startFileCleanupScheduler();
// 启动时建连检查（失败不阻塞启动，见 postgresService.initializeDatabase）
initializeDatabase().then(() => {
  server.listen(PORT, () => {
    console.log(`========================================`);
    console.log(`[Server] 服务器正在运行，端口: ${PORT}`);
    console.log(`[Server] Socket.IO 监听路径: ${io.path()}`);
    console.log(`[Server] 请确保Nginx已正确配置代理到此端口`);
    console.log(`========================================`);
  });
}).catch((err) => {
  console.error('[Server] 数据库初始化异常，仍尝试启动:', err);
  server.listen(PORT, () => {
    console.log(`[Server] 服务器正在运行，端口: ${PORT}（数据库初始化异常）`);
  });
});

export default app;