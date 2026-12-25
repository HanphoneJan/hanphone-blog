import test from 'node:test';
import assert from 'node:assert/strict';
import {
  CallRegistry,
  describeCallEnd,
  shouldRecordCall,
} from '../src/callState.ts';
import { buildIceConfig } from '../src/rtcCredentials.ts';

function createRing(registry: CallRegistry, overrides: Partial<Parameters<CallRegistry['create']>[0]> = {}) {
  return registry.create({
    callId: 'call-1',
    callerId: 42,
    calleeId: 1000,
    callerType: '0',
    media: 'audio',
    callerSocketId: 'caller-sock',
    now: 1000,
    ringTimeoutMs: 45000,
    ...overrides,
  });
}

test('普通用户呼叫管理员：只有管理员可以接听，首个接听绑定 socket', () => {
  const registry = new CallRegistry();
  const created = createRing(registry);
  assert.equal(created.ok, true);
  if (!created.ok) return;
  const { session } = created;
  assert.equal(session.phase, 'ringing');

  const byUser = registry.accept(session.callId, 42, '0', 'bad', 1100);
  assert.equal(byUser.ok, false);

  const accepted = registry.accept(session.callId, 1000, '1', 'callee-sock', 1200);
  assert.equal(accepted.ok, true);
  if (!accepted.ok) return;
  assert.equal(accepted.session.phase, 'accepted');
  assert.equal(accepted.session.calleeSocketId, 'callee-sock');

  const second = registry.accept(session.callId, 1000, '1', 'other-sock', 1300);
  assert.equal(second.ok, false);
  if (!second.ok) assert.equal(second.code, 'invalid_state');
});

test('同一用户忙线时拒绝创建新通话', () => {
  const registry = new CallRegistry();
  assert.equal(createRing(registry).ok, true);
  const busy = createRing(registry, { callId: 'call-2', callerId: 99, calleeId: 42, callerType: '1' });
  assert.equal(busy.ok, false);
  if (!busy.ok) assert.equal(busy.code, 'busy');
});

test('offer/answer 仅转发给已接听的对端 socket', () => {
  const registry = new CallRegistry();
  const created = createRing(registry);
  assert.equal(created.ok, true);
  if (!created.ok) return;
  const result = registry.accept('call-1', 1000, '1', 'callee-sock', 1200);
  assert.equal(result.ok, true);
  if (!result.ok) return;
  const active = registry.markActive('call-1', 42, '0');
  assert.equal(active.ok, true);
  const peer = registry.peerSocketFor('call-1', { callId: 'call-1', userId: 42, userType: '0' });
  assert.equal(peer.ok, true);
  if (peer.ok) assert.equal(peer.session, 'callee-sock');
  const wrong = registry.peerSocketFor('call-1', { callId: 'call-1', userId: 777, userType: '0' });
  assert.equal(wrong.ok, false);
});

test('清理过期呼叫并只移除一次', () => {
  const registry = new CallRegistry();
  createRing(registry);
  assert.equal(registry.cleanupExpired(1000 + 45000).length, 1);
  const removed = registry.remove('call-1');
  assert.ok(removed);
  assert.equal(registry.remove('call-1'), undefined);
  assert.equal(registry.isBusy(42), false);
  assert.equal(registry.isBusy(1000), false);
});

test('通话记录文案与过滤规则', () => {
  assert.equal(describeCallEnd('completed', 'video', 125), '[视频通话] 已结束 02:05');
  assert.equal(describeCallEnd('missed', 'audio', 0), '[语音通话] 未接');
  assert.equal(describeCallEnd('rejected', 'audio', 0), '[语音通话] 已拒绝');
  assert.equal(shouldRecordCall('answered_elsewhere'), false);
  assert.equal(shouldRecordCall('completed'), true);
});

test('TURN 临时凭证使用 HMAC-SHA1 且用户名含过期时间', () => {
  const prevHost = process.env.TURN_HOST;
  const prevPort = process.env.TURN_PORT;
  const prevTls = process.env.TURN_TLS_PORT;
  const prevSecret = process.env.TURN_AUTH_SECRET;
  const prevTtl = process.env.TURN_TTL_SECONDS;
  process.env.TURN_HOST = 'turn.example.com';
  process.env.TURN_PORT = '3478';
  process.env.TURN_TLS_PORT = '5349';
  process.env.TURN_AUTH_SECRET = 'secret';
  process.env.TURN_TTL_SECONDS = '600';
  try {
    const config = buildIceConfig(42, 1000);
    assert.equal(config.ttl, 600);
    const turn = config.iceServers.find((item) => {
      const urls = Array.isArray(item.urls) ? item.urls : [item.urls];
      return urls.some((url) => url.startsWith('turn:'));
    });
    assert.ok(turn);
    assert.equal(turn?.username, '1600:42');
    assert.ok(turn?.credential);
  } finally {
    if (prevHost === undefined) delete process.env.TURN_HOST; else process.env.TURN_HOST = prevHost;
    if (prevPort === undefined) delete process.env.TURN_PORT; else process.env.TURN_PORT = prevPort;
    if (prevTls === undefined) delete process.env.TURN_TLS_PORT; else process.env.TURN_TLS_PORT = prevTls;
    if (prevSecret === undefined) delete process.env.TURN_AUTH_SECRET; else process.env.TURN_AUTH_SECRET = prevSecret;
    if (prevTtl === undefined) delete process.env.TURN_TTL_SECONDS; else process.env.TURN_TTL_SECONDS = prevTtl;
  }
});
