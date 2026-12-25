import crypto from 'node:crypto';
import type { Server as SocketIOServer, Socket } from 'socket.io';
import { ADMIN_ROOM, PostgresService } from './postgresService.js';
import {
  CallRegistry,
  describeCallEnd,
  shouldRecordCall,
  type CallEndReason,
  type CallMedia,
  type CallSession,
} from './callState.js';
import type { ClientToServerEvents, PrivateMessage, ServerToClientEvents, User } from './types.js';

type ChatServer = SocketIOServer<ClientToServerEvents, ServerToClientEvents>;
type ChatSocket = Socket<ClientToServerEvents, ServerToClientEvents>;

const RING_TIMEOUT_MS = 45_000;
const INVITE_WINDOW_MS = 60_000;
const INVITE_MAX_PER_WINDOW = 5;

interface RegisterCallHandlerOptions {
  ringTimeoutMs?: number;
  registry?: CallRegistry;
}

function userSummary(user: User) {
  return {
    id: user.id,
    username: user.username,
    nickname: user.nickname || user.username,
    avatar: user.avatar || '',
    type: user.type,
  };
}

function isCallMedia(value: unknown): value is CallMedia {
  return value === 'audio' || value === 'video';
}

function isNonEmptyString(value: unknown): value is string {
  return typeof value === 'string' && value.trim().length > 0;
}

export function registerCallHandler(io: ChatServer, options: RegisterCallHandlerOptions = {}): void {
  const registry = options.registry ?? new CallRegistry();
  const ringTimeoutMs = options.ringTimeoutMs ?? RING_TIMEOUT_MS;
  const timers = new Map<string, NodeJS.Timeout>();
  const inviteTimes = new Map<number, number[]>();

  function clearTimer(callId: string): void {
    const timer = timers.get(callId);
    if (timer) {
      clearTimeout(timer);
      timers.delete(callId);
    }
  }

  function roomForCallee(session: Pick<CallSession, 'callerType' | 'calleeId'>): string {
    // 普通用户呼叫时，被叫是管理员集合（ADMIN_ROOM 房间）；
    // 管理员呼叫时，被叫是具体普通用户房间。
    return session.callerType === '0' ? ADMIN_ROOM.toString() : session.calleeId.toString();
  }

  function getSocketUser(socket: ChatSocket): User | undefined {
    const user = socket.data?.user as User | undefined;
    return user && (user.type === '0' || user.type === '1') ? user : undefined;
  }

  function acceptRateLimit(userId: number, now: number): boolean {
    const list = (inviteTimes.get(userId) ?? []).filter((ts) => now - ts < INVITE_WINDOW_MS);
    if (list.length >= INVITE_MAX_PER_WINDOW) {
      inviteTimes.set(userId, list);
      return false;
    }
    list.push(now);
    inviteTimes.set(userId, list);
    return true;
  }

  interface EndedCall {
    durationSec: number;
    message?: PrivateMessage;
    session: CallSession;
  }

  /**
   * 结束并清理一个通话：只生效一次；负责落库、写通话记录消息，但不发 UI 终止事件
   * （由具体事件处理逻辑决定通知谁）。返回 null 表示已被其他路径结束。
   */
  async function endCall(session: CallSession, reason: CallEndReason): Promise<EndedCall | null> {
    const removed = registry.remove(session.callId);
    if (!removed) return null;
    clearTimer(removed.callId);

    const now = Date.now();
    const durationSec = removed.acceptedAt
      ? Math.max(0, Math.floor((now - removed.acceptedAt) / 1000))
      : 0;

    void PostgresService.finishCallSession({
      callId: removed.callId,
      status: 'ended',
      endReason: reason,
      durationSec,
    });

    let message: PrivateMessage | undefined;
    if (shouldRecordCall(reason)) {
      try {
        const content = describeCallEnd(reason, removed.media, durationSec);
        message = await PostgresService.saveCallRecordMessage({
          callId: removed.callId,
          callerId: removed.callerId,
          calleeId: removed.calleeId,
          media: removed.media,
          status: reason,
          durationSec,
          content,
        });
      } catch (error) {
        console.error('[Call] 写入通话记录失败:', error);
      }
    }
    return { durationSec, message, session: removed };
  }

  /** 把通话记录消息实时推给双方（不在线/已断开的 socket 会被 Socket.IO 忽略）。 */
  function pushRecordMessage(ended: EndedCall): void {
    if (!ended.message) return;
    const session = ended.session;
    io.to(session.callerSocketId).emit('message', ended.message);
    if (session.calleeSocketId) {
      io.to(session.calleeSocketId).emit('message', ended.message);
    } else {
      io.to(roomForCallee(session)).emit('message', ended.message);
    }
  }

  io.on('connection', (socket: ChatSocket) => {
    socket.on('call:invite', async (payload) => {
      const caller = getSocketUser(socket);
      if (!caller) {
        socket.emit('call:error', { message: '请先登录后再发起通话' });
        return;
      }
      if (!payload || typeof payload !== 'object') {
        socket.emit('call:error', { message: '无效的通话参数' });
        return;
      }
      const toUserId = Number(payload.toUserId);
      const media = payload.media;
      if (!Number.isInteger(toUserId) || toUserId <= 0 || !isCallMedia(media)) {
        socket.emit('call:error', { message: '无效的通话参数' });
        return;
      }
      if (caller.type === '0' && toUserId !== ADMIN_ROOM) {
        socket.emit('call:error', { message: '只能呼叫博主' });
        return;
      }
      if (caller.type === '1') {
        if (toUserId === caller.id) {
          socket.emit('call:error', { message: '不能呼叫自己' });
          return;
        }
        const target = await PostgresService.getUserById(toUserId);
        if (!target || target.type !== '0') {
          socket.emit('call:error', { message: '目标用户不存在' });
          return;
        }
      }

      const now = Date.now();
      if (!acceptRateLimit(caller.id, now)) {
        socket.emit('call:error', { message: '呼叫过于频繁，请稍后再试' });
        return;
      }

      const calleeId = caller.type === '0' ? ADMIN_ROOM : toUserId;
      const callId = crypto.randomUUID();
      const created = registry.create({
        callId,
        callerId: caller.id,
        calleeId,
        callerType: caller.type as '0' | '1',
        media,
        callerSocketId: socket.id,
        now,
        ringTimeoutMs,
      });
      if (!created.ok) {
        if (created.code === 'busy') {
          socket.emit('call:busy', {});
        } else {
          socket.emit('call:error', { message: '当前无法发起通话' });
        }
        return;
      }
      const session = created.session;

      void PostgresService.createCallSession({
        callId: session.callId,
        callerId: session.callerId,
        calleeId: session.calleeId,
        media: session.media,
      });

      socket.emit('call:ringing', {
        callId: session.callId,
        toUserId: session.calleeId,
        media: session.media,
        expiresAt: session.expiresAt,
      });

      const calleeRoom = roomForCallee(session);
      const calleeOnline = io.sockets.adapter.rooms.has(calleeRoom);
      if (!calleeOnline) {
        const ended = await endCall(session, 'offline');
        if (ended) {
          pushRecordMessage(ended);
          socket.emit('call:unavailable', { callId: session.callId });
        }
        return;
      }

      io.to(calleeRoom).emit('call:incoming', {
        callId: session.callId,
        fromUser: userSummary(caller),
        media: session.media,
        expiresAt: session.expiresAt,
      });

      const timer = setTimeout(() => {
        timers.delete(session.callId);
        const active = registry.get(session.callId);
        if (!active || active.phase !== 'ringing') return;
        void (async () => {
          const ended = await endCall(active, 'missed');
          if (!ended) return;
          pushRecordMessage(ended);
          io.to(active.callerSocketId).emit('call:timeout', { callId: active.callId });
          io.to(roomForCallee(active)).emit('call:ended', {
            callId: active.callId,
            reason: 'missed',
            durationSec: 0,
          });
        })().catch((error) => console.error('[Call] 振铃超时处理失败:', error));
      }, ringTimeoutMs);
      timers.set(session.callId, timer);
    });

    socket.on('call:accept', async (payload) => {
      const user = getSocketUser(socket);
      if (!user) return;
      if (!payload || !isNonEmptyString(payload.callId)) {
        socket.emit('call:error', { message: '无效的通话' });
        return;
      }
      const result = registry.accept(payload.callId, user.id, user.type as '0' | '1', socket.id, Date.now());
      if (!result.ok) {
        if (result.code === 'invalid_state') {
          const existing = registry.get(payload.callId);
          const elsewhere = !!(existing && existing.calleeSocketId && existing.calleeSocketId !== socket.id);
          socket.emit('call:ended', {
            callId: payload.callId,
            reason: elsewhere ? 'answered_elsewhere' : 'failed',
            durationSec: 0,
          });
        } else if (result.code === 'not_found') {
          socket.emit('call:ended', {
            callId: payload.callId,
            reason: 'cancelled',
            durationSec: 0,
          });
        } else {
          socket.emit('call:error', { callId: payload.callId, message: '无权接听该通话' });
        }
        return;
      }
      const session = result.session;
      clearTimer(session.callId);
      void PostgresService.markCallSessionAccepted(session.callId);
      io.to(session.callerSocketId).emit('call:accepted', { callId: session.callId });
      // 其余被叫设备停止振铃
      io.to(roomForCallee(session)).except(socket.id).emit('call:ended', {
        callId: session.callId,
        reason: 'answered_elsewhere',
        durationSec: 0,
      });
    });

    socket.on('call:reject', async (payload) => {
      const user = getSocketUser(socket);
      if (!user || !payload || !isNonEmptyString(payload.callId)) return;
      const session = registry.get(payload.callId);
      if (!session) return;
      if (!CallRegistry.isCallee(session, user.id, user.type as '0' | '1') || session.phase !== 'ringing') {
        socket.emit('call:error', { callId: payload.callId, message: '当前无法拒接该通话' });
        return;
      }
      const ended = await endCall(session, 'rejected');
      if (!ended) return;
      pushRecordMessage(ended);
      io.to(session.callerSocketId).emit('call:rejected', { callId: session.callId });
      io.to(roomForCallee(session)).except(socket.id).emit('call:ended', {
        callId: session.callId,
        reason: 'rejected',
        durationSec: 0,
      });
    });

    socket.on('call:cancel', async (payload) => {
      const user = getSocketUser(socket);
      if (!user || !payload || !isNonEmptyString(payload.callId)) return;
      const session = registry.get(payload.callId);
      if (!session) return;
      if (!CallRegistry.isCaller(session, user.id, user.type as '0' | '1') || session.phase !== 'ringing') {
        socket.emit('call:error', { callId: payload.callId, message: '当前无法取消该通话' });
        return;
      }
      const ended = await endCall(session, 'cancelled');
      if (!ended) return;
      pushRecordMessage(ended);
      io.to(session.callerSocketId).emit('call:ended', {
        callId: session.callId,
        reason: 'cancelled',
        durationSec: 0,
      });
      io.to(roomForCallee(session)).emit('call:cancelled', {
        callId: session.callId,
        reason: 'cancelled',
      });
    });

    socket.on('call:offer', (payload) => {
      const user = getSocketUser(socket);
      if (!user || !payload || !isNonEmptyString(payload.callId) || !isNonEmptyString(payload.sdp)) return;
      const session = registry.get(payload.callId);
      if (!session) {
        socket.emit('call:error', { callId: payload.callId, message: '通话已结束' });
        return;
      }
      const active = registry.markActive(payload.callId, user.id, user.type as '0' | '1');
      if (!active.ok) {
        socket.emit('call:error', { callId: payload.callId, message: '通话状态异常' });
        return;
      }
      const peer = registry.peerSocketFor(payload.callId, {
        callId: payload.callId,
        userId: user.id,
        userType: user.type as '0' | '1',
      });
      if (!peer.ok) {
        socket.emit('call:error', { callId: payload.callId, message: '对端尚未接听' });
        return;
      }
      io.to(peer.session).emit('call:offer', { callId: payload.callId, sdp: payload.sdp });
    });

    socket.on('call:answer', (payload) => {
      const user = getSocketUser(socket);
      if (!user || !payload || !isNonEmptyString(payload.callId) || !isNonEmptyString(payload.sdp)) return;
      const session = registry.get(payload.callId);
      if (!session) {
        socket.emit('call:error', { callId: payload.callId, message: '通话已结束' });
        return;
      }
      if (!CallRegistry.isCallee(session, user.id, user.type as '0' | '1')) {
        socket.emit('call:error', { callId: payload.callId, message: '无权操作该通话' });
        return;
      }
      const peer = registry.peerSocketFor(payload.callId, {
        callId: payload.callId,
        userId: user.id,
        userType: user.type as '0' | '1',
      });
      if (!peer.ok) {
        socket.emit('call:error', { callId: payload.callId, message: '对端不在线' });
        return;
      }
      io.to(peer.session).emit('call:answer', { callId: payload.callId, sdp: payload.sdp });
    });

    socket.on('call:ice', (payload) => {
      const user = getSocketUser(socket);
      if (!user || !payload || !isNonEmptyString(payload.callId) || payload.candidate == null) return;
      const session = registry.get(payload.callId);
      if (!session) return;
      const peer = registry.peerSocketFor(payload.callId, {
        callId: payload.callId,
        userId: user.id,
        userType: user.type as '0' | '1',
      });
      if (!peer.ok) return;
      io.to(peer.session).emit('call:ice', { callId: payload.callId, candidate: payload.candidate });
    });

    socket.on('call:hangup', async (payload) => {
      const user = getSocketUser(socket);
      if (!user || !payload || !isNonEmptyString(payload.callId)) return;
      const session = registry.get(payload.callId);
      if (!session) return;
      const isCaller = CallRegistry.isCaller(session, user.id, user.type as '0' | '1');
      const isCallee = CallRegistry.isCallee(session, user.id, user.type as '0' | '1');
      if (!isCaller && !isCallee) {
        socket.emit('call:error', { callId: payload.callId, message: '无权操作该通话' });
        return;
      }
      if (session.phase === 'ringing') {
        if (isCaller) {
          const ended = await endCall(session, 'cancelled');
          if (!ended) return;
          pushRecordMessage(ended);
          io.to(session.callerSocketId).emit('call:ended', {
            callId: session.callId,
            reason: 'cancelled',
            durationSec: 0,
          });
          io.to(roomForCallee(session)).emit('call:cancelled', {
            callId: session.callId,
            reason: 'cancelled',
          });
        } else {
          const ended = await endCall(session, 'rejected');
          if (!ended) return;
          pushRecordMessage(ended);
          io.to(session.callerSocketId).emit('call:rejected', { callId: session.callId });
          io.to(roomForCallee(session)).except(socket.id).emit('call:ended', {
            callId: session.callId,
            reason: 'rejected',
            durationSec: 0,
          });
        }
        return;
      }
      const ended = await endCall(session, 'completed');
      if (!ended) return;
      pushRecordMessage(ended);
      const data = { callId: session.callId, reason: 'completed', durationSec: ended.durationSec };
      io.to(session.callerSocketId).emit('call:ended', data);
      if (session.calleeSocketId) {
        io.to(session.calleeSocketId).emit('call:ended', data);
      } else {
        io.to(roomForCallee(session)).emit('call:ended', data);
      }
    });

    socket.on('disconnect', () => {
      // 只处理已绑定到该 socket 的通话；被叫多设备振铃时某个未接听设备断开不影响呼叫。
      const session = registry.findBySocket(socket.id);
      if (!session) return;
      const isCaller = session.callerSocketId === socket.id;
      void (async () => {
        const reason: CallEndReason = 'disconnected';
        const ended = await endCall(session, reason);
        if (!ended) return;
        pushRecordMessage(ended);
        if (isCaller) {
          io.to(roomForCallee(session)).emit('call:ended', {
            callId: session.callId,
            reason,
            durationSec: ended.durationSec,
          });
        } else if (session.calleeSocketId && session.calleeSocketId !== socket.id) {
          io.to(session.callerSocketId).emit('call:ended', {
            callId: session.callId,
            reason,
            durationSec: ended.durationSec,
          });
        } else {
          io.to(session.callerSocketId).emit('call:ended', {
            callId: session.callId,
            reason,
            durationSec: ended.durationSec,
          });
        }
      })().catch((error) => console.error('[Call] 断线清理失败:', error));
    });
  });
}
