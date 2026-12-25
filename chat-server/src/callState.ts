/**
 * 1:1 通话的纯状态机（不依赖 Socket.IO / 数据库，便于单测）。
 *
 * 状态：ringing → accepted → active → ended
 * 任一非 active 阶段可被取消、拒接、超时或失败终结。
 */

export type CallMedia = 'audio' | 'video';

export type CallPhase = 'ringing' | 'accepted' | 'active';

export type CallEndReason =
  | 'completed'
  | 'missed'
  | 'rejected'
  | 'cancelled'
  | 'busy'
  | 'offline'
  | 'failed'
  | 'disconnected'
  | 'answered_elsewhere';

export interface CallSession {
  callId: string;
  callerId: number;
  calleeId: number;
  callerType: '0' | '1';
  media: CallMedia;
  phase: CallPhase;
  callerSocketId: string;
  calleeSocketId?: string;
  createdAt: number;
  acceptedAt?: number;
  expiresAt: number;
}

export interface CreateCallInput {
  callId: string;
  callerId: number;
  calleeId: number;
  callerType: '0' | '1';
  media: CallMedia;
  callerSocketId: string;
  now: number;
  ringTimeoutMs: number;
}

export interface CallLookup {
  callId: string;
  userId: number;
  userType: '0' | '1';
}

export type CallResult<T> =
  | { ok: true; session: T }
  | { ok: false; code: 'not_found' | 'busy' | 'forbidden' | 'invalid_state' };

export class CallRegistry {
  private calls = new Map<string, CallSession>();
  private activeByUser = new Map<number, string>();

  get size(): number {
    return this.calls.size;
  }

  get(callId: string): CallSession | undefined {
    return this.calls.get(callId);
  }

  /** 用户当前活动通话（忙碌判断） */
  activeCallOf(userId: number): CallSession | undefined {
    const callId = this.activeByUser.get(userId);
    return callId ? this.calls.get(callId) : undefined;
  }

  isBusy(userId: number): boolean {
    return this.activeByUser.has(userId);
  }

  create(input: CreateCallInput): CallResult<CallSession> {
    if (this.calls.has(input.callId)) {
      return { ok: false, code: 'invalid_state' };
    }
    if (this.isBusy(input.callerId) || this.isBusy(input.calleeId)) {
      return { ok: false, code: 'busy' };
    }
    const session: CallSession = {
      callId: input.callId,
      callerId: input.callerId,
      calleeId: input.calleeId,
      callerType: input.callerType,
      media: input.media,
      phase: 'ringing',
      callerSocketId: input.callerSocketId,
      createdAt: input.now,
      expiresAt: input.now + input.ringTimeoutMs,
    };
    this.calls.set(session.callId, session);
    this.activeByUser.set(session.callerId, session.callId);
    this.activeByUser.set(session.calleeId, session.callId);
    return { ok: true, session };
  }

  /** 被叫角色的校验：普通用户呼叫时，任何管理员都可以接听（共享 ADMIN_ROOM）。 */
  static isCallee(session: CallSession, userId: number, userType: '0' | '1'): boolean {
    if (session.callerType === '0') {
      return userType === '1';
    }
    return userType === '0' && session.calleeId === userId;
  }

  static isCaller(session: CallSession, userId: number, userType: '0' | '1'): boolean {
    return session.callerId === userId && session.callerType === userType;
  }

  static isParticipant(session: CallSession, lookup: Omit<CallLookup, 'callId'>): boolean {
    return (
      CallRegistry.isCaller(session, lookup.userId, lookup.userType) ||
      CallRegistry.isCallee(session, lookup.userId, lookup.userType)
    );
  }

  /** 被叫接听：只允许在 ringing 阶段，由被叫执行；首个接听的 socket 绑定为 calleeSocketId。 */
  accept(callId: string, userId: number, userType: '0' | '1', socketId: string, now: number): CallResult<CallSession> {
    const session = this.calls.get(callId);
    if (!session) return { ok: false, code: 'not_found' };
    if (!CallRegistry.isCallee(session, userId, userType)) return { ok: false, code: 'forbidden' };
    if (session.phase !== 'ringing') return { ok: false, code: 'invalid_state' };
    session.phase = 'accepted';
    session.acceptedAt = now;
    session.calleeSocketId = socketId;
    return { ok: true, session };
  }

  /** 主叫发出 offer 后进入 active（仅已接听、由主叫执行）。 */
  markActive(callId: string, userId: number, userType: '0' | '1'): CallResult<CallSession> {
    const session = this.calls.get(callId);
    if (!session) return { ok: false, code: 'not_found' };
    if (!CallRegistry.isCaller(session, userId, userType)) return { ok: false, code: 'forbidden' };
    if (session.phase !== 'accepted' && session.phase !== 'active') {
      return { ok: false, code: 'invalid_state' };
    }
    session.phase = 'active';
    return { ok: true, session };
  }

  /** 校验 SDP/ICE 的发送者属于该通话，返回需要转发到的对端 socket。 */
  peerSocketFor(callId: string, lookup: CallLookup): CallResult<string> {
    const session = this.calls.get(callId);
    if (!session) return { ok: false, code: 'not_found' };
    if (CallRegistry.isCaller(session, lookup.userId, lookup.userType)) {
      if (!session.calleeSocketId) return { ok: false, code: 'invalid_state' };
      return { ok: true, session: session.calleeSocketId };
    }
    if (CallRegistry.isCallee(session, lookup.userId, lookup.userType)) {
      return { ok: true, session: session.callerSocketId };
    }
    return { ok: false, code: 'forbidden' };
  }

  /** 从通话中移除并返回会话；重复调用返回 undefined，保证只记一次终态。 */
  remove(callId: string): CallSession | undefined {
    const session = this.calls.get(callId);
    if (!session) return undefined;
    this.calls.delete(callId);
    if (this.activeByUser.get(session.callerId) === callId) {
      this.activeByUser.delete(session.callerId);
    }
    if (this.activeByUser.get(session.calleeId) === callId) {
      this.activeByUser.delete(session.calleeId);
    }
    return session;
  }

  /** socket 断开时返回其参与的活动通话（可能为 0 或 1 个）。 */
  findBySocket(socketId: string): CallSession | undefined {
    for (const session of this.calls.values()) {
      if (session.callerSocketId === socketId || session.calleeSocketId === socketId) {
        return session;
      }
    }
    return undefined;
  }

  /** 清理已过期的未接通话，返回被清理的会话列表。 */
  cleanupExpired(now: number): CallSession[] {
    const expired: CallSession[] = [];
    for (const session of this.calls.values()) {
      if (session.phase === 'ringing' && now >= session.expiresAt) {
        expired.push(session);
      }
    }
    return expired;
  }
}

export function describeCallEnd(reason: CallEndReason, media: CallMedia, durationSec: number): string {
  const label = media === 'video' ? '视频通话' : '语音通话';
  if (reason === 'missed') return `[${label}] 未接`;
  if (reason === 'rejected') return `[${label}] 已拒绝`;
  if (reason === 'cancelled') return `[${label}] 已取消`;
  if (reason === 'busy') return `[${label}] 对方忙线`;
  if (reason === 'offline') return `[${label}] 对方不在线`;
  if (reason === 'failed' || reason === 'disconnected') return `[${label}] 通话中断`;
  const total = Math.max(0, Math.floor(durationSec));
  const mm = Math.floor(total / 60).toString().padStart(2, '0');
  const ss = (total % 60).toString().padStart(2, '0');
  return `[${label}] 已结束 ${mm}:${ss}`;
}

/** 终止原因是否应当落一条私信记录（answered_elsewhere 只关掉其他设备，不记录）。 */
export function shouldRecordCall(reason: CallEndReason): boolean {
  return reason !== 'answered_elsewhere';
}
