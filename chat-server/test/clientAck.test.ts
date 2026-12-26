import test from 'node:test';
import assert from 'node:assert/strict';
import { normalizeClientTempId, recallMessage, rememberMessage } from '../src/clientAck.js';

test('clientTempId 归一化：只接受非空短字符串', () => {
  assert.equal(normalizeClientTempId('  abc  '), 'abc');
  assert.equal(normalizeClientTempId(''), null);
  assert.equal(normalizeClientTempId('   '), null);
  assert.equal(normalizeClientTempId(123), null);
  assert.equal(normalizeClientTempId('x'.repeat(129)), null);
});

test('同一 owner + clientTempId 可重放已保存消息，不同 owner 不串', () => {
  const msg = { id: 42, content: 'hello' };
  rememberMessage('private:1', 'tmp-1', msg);
  assert.deepEqual(recallMessage('private:1', 'tmp-1'), msg);
  assert.equal(recallMessage('private:2', 'tmp-1'), null);
  assert.equal(recallMessage('private:1', 'tmp-2'), null);
});
