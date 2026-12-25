import test from 'node:test';
import assert from 'node:assert/strict';
import { registerCallHandler } from '../src/callHandler.ts';
import { PostgresService } from '../src/postgresService.ts';
import type { PrivateMessage, User } from '../src/types.ts';

type Handler = (...args: any[]) => any;

class FakeSocket {
  handlers = new Map<string, Handler[]>();
  received: Array<{ event: string; data: any }> = [];
  data: { user?: User };
  constructor(public id: string, user?: User) {
    this.data = { user };
  }
  on(event: string, handler: Handler) {
    const list = this.handlers.get(event) ?? [];
    list.push(handler);
    this.handlers.set(event, list);
  }
  emit(event: string, data: any) {
    this.received.push({ event, data });
  }
  async trigger(event: string, ...args: any[]) {
    const list = this.handlers.get(event) ?? [];
    for (const handler of list) await handler(...args);
  }
  last(event: string) {
    return [...this.received].reverse().find((item) => item.event === event)?.data;
  }
  count(event: string) {
    return this.received.filter((item) => item.event === event).length;
  }
}

class FakeIo {
  roomSockets = new Map<string, Set<FakeSocket>>();
  connectionHandler?: (socket: FakeSocket) => void;
  sockets = { adapter: { rooms: this.roomSockets } };
  on(event: string, handler: (socket: FakeSocket) => void) {
    if (event === 'connection') this.connectionHandler = handler;
  }
  addSocket(rooms: string[], user?: User) {
    const id = `sock-${rooms.join('-')}-${this.roomSockets.size}`;
    const socket = new FakeSocket(id, user);
    // Socket.IO 每个 socket 也自动拥有以自身 id 命名的房间（服务端用 io.to(socketId) 定向）
    for (const room of [id, ...rooms]) {
      const set = this.roomSockets.get(room) ?? new Set<FakeSocket>();
      set.add(socket);
      this.roomSockets.set(room, set);
    }
    this.connectionHandler?.(socket);
    return socket;
  }
  to(room: string) {
    const io = this;
    let excluded: string[] = [];
    const operator = {
      except(id: string) {
        excluded = [...excluded, id];
        return operator;
      },
      emit(event: string, data: any) {
        for (const socket of io.roomSockets.get(room) ?? []) {
          if (!excluded.includes(socket.id)) socket.received.push({ event, data });
        }
      },
    };
    return operator;
  }
}

function user(id: number, type: '0' | '1'): User {
  return {
    id,
    username: `u${id}`,
    nickname: `用户${id}`,
    email: '',
    avatar: '',
    type,
    createTime: '',
    updateTime: '',
    password: '',
    lastLoginTime: '',
    loginProvince: '',
    loginCity: '',
    loginLat: 0,
    loginLng: 0,
    isOnline: true,
  };
}

const savedMessages: PrivateMessage[] = [];
const finishedCalls: Array<{ callId: string; endReason: string; durationSec: number }> = [];

// 阻断数据库访问：只验证信令与记录调用
(PostgresService as any).createCallSession = async () => {};
(PostgresService as any).markCallSessionAccepted = async () => {};
(PostgresService as any).finishCallSession = async (input: any) => {
  finishedCalls.push({ callId: input.callId, endReason: input.endReason, durationSec: input.durationSec });
};
(PostgresService as any).saveCallRecordMessage = async (input: any) => {
  const message: PrivateMessage = {
    id: 100 + savedMessages.length,
    senderId: input.callerId,
    receiverId: input.calleeId,
    content: input.content,
    timestamp: new Date(),
    isRead: false,
    kind: 'call',
    meta: {
      callId: input.callId,
      media: input.media,
      status: input.status,
      durationSec: input.durationSec,
    },
  };
  savedMessages.push(message);
  return message;
};
(PostgresService as any).getUserById = async (id: number) => (id === 7 ? user(7, '0') : null);
(PostgresService as any).getApi = undefined;

test('完整通话：邀请 → 接听 → offer/answer/ice → 挂断并记录', async () => {
  savedMessages.length = 0;
  finishedCalls.length = 0;
  const io = new FakeIo();
  registerCallHandler(io as any);
  const caller = io.addSocket(['7'], user(7, '0'));
  const admin = io.addSocket(['1000'], user(1000, '1'));

  await caller.trigger('call:invite', { toUserId: 1000, media: 'video' });
  const ringing = caller.last('call:ringing');
  assert.ok(ringing?.callId);
  assert.equal(admin.last('call:incoming')?.media, 'video');
  assert.equal(admin.last('call:incoming')?.fromUser.nickname, '用户7');

  await admin.trigger('call:accept', { callId: ringing.callId });
  assert.deepEqual(caller.last('call:accepted'), { callId: ringing.callId });

  caller.trigger('call:offer', { callId: ringing.callId, sdp: 'offer-sdp' });
  assert.equal(admin.last('call:offer')?.sdp, 'offer-sdp');

  admin.trigger('call:answer', { callId: ringing.callId, sdp: 'answer-sdp' });
  assert.equal(caller.last('call:answer')?.sdp, 'answer-sdp');

  admin.trigger('call:ice', {
    callId: ringing.callId,
    candidate: { candidate: 'cand', sdpMid: '0', sdpMLineIndex: 0 },
  });
  assert.equal(caller.last('call:ice')?.candidate.candidate, 'cand');

  await admin.trigger('call:hangup', { callId: ringing.callId });
  assert.equal(caller.last('call:ended')?.reason, 'completed');
  assert.equal(admin.last('call:ended')?.reason, 'completed');
  assert.equal(savedMessages.length, 1);
  assert.equal(savedMessages[0].kind, 'call');
  assert.match(savedMessages[0].content, /^\[视频通话\] 已结束/);
  assert.equal(finishedCalls[0].endReason, 'completed');
  // 通话后用户可以再次呼叫（占用已清理）
  await caller.trigger('call:invite', { toUserId: 1000, media: 'audio' });
  assert.ok(caller.last('call:ringing')?.callId !== ringing.callId);
  const second = caller.last('call:ringing');
  await caller.trigger('call:cancel', { callId: second.callId });
});

test('被叫不在线 / 拒接 / 忙线 / 超时', async () => {
  savedMessages.length = 0;
  finishedCalls.length = 0;

  const offlineIo = new FakeIo();
  registerCallHandler(offlineIo as any);
  const offlineCaller = offlineIo.addSocket(['7'], user(7, '0'));
  await offlineCaller.trigger('call:invite', { toUserId: 1000, media: 'audio' });
  assert.ok(offlineCaller.last('call:unavailable'));
  assert.equal(savedMessages.length, 1);
  assert.equal(savedMessages[0].meta && (savedMessages[0].meta as any).status, 'offline');

  const io = new FakeIo();
  registerCallHandler(io as any);
  const caller = io.addSocket(['7'], user(7, '0'));
  const admin = io.addSocket(['1000'], user(1000, '1'));

  await caller.trigger('call:invite', { toUserId: 1000, media: 'audio' });
  const first = caller.last('call:ringing');
  await admin.trigger('call:reject', { callId: first.callId });
  assert.deepEqual(caller.last('call:rejected'), { callId: first.callId });

  // 忙线：同一用户正在呼叫时再次邀请
  await caller.trigger('call:invite', { toUserId: 1000, media: 'audio' });
  const ringing = caller.last('call:ringing');
  await caller.trigger('call:invite', { toUserId: 1000, media: 'video' });
  assert.ok(caller.last('call:busy'));
  await caller.trigger('call:cancel', { callId: ringing.callId });

  // 超时
  const timeoutIo = new FakeIo();
  registerCallHandler(timeoutIo as any, { ringTimeoutMs: 15 });
  const tCaller = timeoutIo.addSocket(['7'], user(7, '0'));
  const tAdmin = timeoutIo.addSocket(['1000'], user(1000, '1'));
  await tCaller.trigger('call:invite', { toUserId: 1000, media: 'audio' });
  await new Promise((resolve) => setTimeout(resolve, 60));
  assert.ok(tCaller.last('call:timeout'));
  assert.equal(tAdmin.last('call:ended')?.reason, 'missed');
});

test('多设备：一个设备接听后其余设备收到 answered_elsewhere', async () => {
  const io = new FakeIo();
  registerCallHandler(io as any);
  const caller = io.addSocket(['7'], user(7, '0'));
  const adminA = io.addSocket(['1000'], user(1000, '1'));
  const adminB = io.addSocket(['1000'], user(1000, '1'));
  await caller.trigger('call:invite', { toUserId: 1000, media: 'audio' });
  const ringing = caller.last('call:ringing');
  await adminA.trigger('call:accept', { callId: ringing.callId });
  assert.ok(adminA.last('call:accepted') === undefined);
  assert.equal(adminB.last('call:ended')?.reason, 'answered_elsewhere');
  await adminA.trigger('call:hangup', { callId: ringing.callId });
});

test('管理员呼叫普通用户：权限校验与房间定向', async () => {
  const io = new FakeIo();
  registerCallHandler(io as any);
  const admin = io.addSocket(['1000'], user(1000, '1'));
  const target = io.addSocket(['7'], user(7, '0'));
  await admin.trigger('call:invite', { toUserId: 7, media: 'video' });
  const ringing = admin.last('call:ringing');
  assert.ok(ringing?.callId);
  assert.equal(target.last('call:incoming')?.fromUser.id, 1000);
  await target.trigger('call:accept', { callId: ringing.callId });
  await admin.trigger('call:hangup', { callId: ringing.callId });
});
