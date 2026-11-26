// Host tests execute actual ArkTS policy; no claim of SDK/device validation.
// Run: node app/tool/test_tts_playback_ohos.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const source = readFileSync(new URL('../ohos/entry/src/main/ets/running/TtsPlayback.ets', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(source.replace(/^import .*;\s*$/gm, '').replace('export default ', ''));
const events = [];
class MockRenderer {
  constructor(format) { this.format = format; events.push(['create', ...format]); }
  async start() { events.push(['start']); }
  async write(chunk) { events.push(['write', chunk.byteLength]); return chunk.byteLength; }
  async drain() { events.push(['drain']); }
  async stop() { events.push(['stop']); }
  async release() { events.push(['release']); }
}
const TtsPlayback = new Function('console', `${js}; return TtsPlayback;`)(
  { error() {}, info() {} });
const policy = new TtsPlayback({ create: async (rate, ch, bit) => new MockRenderer([rate, ch, bit]) });
const chunk = size => new ArrayBuffer(size);
const settle = async () => {
  for (let i = 0; i < 12; i++) await new Promise(r => setImmediate(r));
};
const playback = () => events.filter(e => e[0] !== 'create').map(e => e.join(':'));

// 1. 乱序到达按 sequence 排序播放，正常收尾 drain→stop→release。
policy.expectUtterance('a');
policy.startUtterance('a', 24000, 1, 16);
policy.feed('a', 1, chunk(10));
policy.feed('a', 3, chunk(30));
await settle();
assert.deepEqual(events.filter(e => e[0] === 'write').map(e => e[1]), [10]);
policy.feed('a', 2, chunk(20));
policy.complete('a');
await settle();
assert.deepEqual(events.filter(e => e[0] === 'write').map(e => e[1]), [10, 20, 30]);
assert.deepEqual(events[0], ['create', 24000, 1, 16]);
assert.deepEqual(playback(), ['start', 'write:10', 'write:20', 'write:30', 'drain', 'stop', 'release']);
assert.equal(JSON.parse(policy.describe()).active, 0);

// 2. onStart 缺席时按系统缺省格式 16k/单声道/16bit。
events.length = 0;
policy.expectUtterance('dflt');
policy.feed('dflt', 1, chunk(8));
policy.complete('dflt');
await settle();
assert.deepEqual(events[0], ['create', 16000, 1, 16]);

// 3. 队列接续：B 的数据在 A 播放期间缓冲，A 释放后 B 才建渲染器。
events.length = 0;
policy.expectUtterance('q1');
policy.expectUtterance('q2');
policy.feed('q2', 1, chunk(14));
policy.feed('q1', 1, chunk(12));
policy.complete('q2');
policy.complete('q1');
await settle();
assert.deepEqual(events.filter(e => e[0] === 'create').map(e => e[1]), [16000, 16000]);
assert.deepEqual(events.filter(e => e[0] === 'write').map(e => e[1]), [12, 14]);
assert.deepEqual(events.filter(e => e[0] === 'release'), [['release'], ['release']]);

// 4. cancel 立即静音：已建渲染器 stop+release，迟到回调被 epoch 丢弃。
events.length = 0;
policy.expectUtterance('c1');
policy.feed('c1', 1, chunk(16));
await settle();
policy.cancel();
policy.feed('c1', 2, chunk(16));
policy.complete('c1');
await settle();
assert.deepEqual(playback(), ['start', 'write:16', 'stop', 'release']);
assert.equal(JSON.parse(policy.describe()).active, 0);

// 4b. 渲染器尚未创建时 cancel：排队数据直接丢弃，不建渲染器。
events.length = 0;
policy.expectUtterance('c2');
policy.feed('c2', 1, chunk(16));
policy.cancel();
policy.startUtterance('c2', 16000, 1, 16);
policy.feed('c2', 1, chunk(12));
policy.complete('c2');
await settle();
assert.deepEqual(events, []);

// 5. 引擎自播回退（playType 未生效，无音频流）：不建渲染器、不抛错。
policy.expectUtterance('engine-played');
policy.complete('engine-played');
await settle();
assert.equal(JSON.parse(policy.describe()).active, 0);

// 6. 乱序缺口未补齐即完成：已写数据正常，剩余截断，无 drain。
events.length = 0;
policy.expectUtterance('gap');
policy.feed('gap', 1, chunk(6));
await settle();
policy.feed('gap', 3, chunk(6)); // 序号 2 永远不会到
policy.complete('gap');
await settle();
assert.deepEqual(playback(), ['start', 'write:6', 'stop', 'release']);

// 7. 渲染器创建失败：丢弃该段，不影响后续播报。
events.length = 0;
const failing = new TtsPlayback({
  create: async () => { throw new Error('no device'); },
});
failing.expectUtterance('f1');
failing.feed('f1', 1, chunk(4));
failing.complete('f1');
await settle();
failing.expectUtterance('f2');
failing.feed('f2', 1, chunk(4));
failing.complete('f2');
await settle();
assert.equal(JSON.parse(failing.describe()).active, 0);

// Cancellation during drain immediately releases the old renderer and starts the new voice.
events.length = 0;
let unblock;
let renderCount = 0;
const interruptible = new TtsPlayback({ create: async () => {
  const renderer = new MockRenderer([16000, 1, 16]);
  if (++renderCount === 1) renderer.drain = () => new Promise(resolve => { unblock = resolve; });
  return renderer;
}});
interruptible.expectUtterance('old');
interruptible.feed('old', 1, chunk(4));
interruptible.complete('old');
await settle();
interruptible.cancel();
interruptible.expectUtterance('new');
interruptible.feed('new', 1, chunk(8));
interruptible.complete('new');
await settle();
assert.deepEqual(events.filter(e => e[0] === 'write').map(e => e[1]), [4, 8]);
unblock();
await settle();
assert.equal(events.filter(e => e[0] === 'release').length, 2);
console.info('tts playback policy: all host assertions passed');
