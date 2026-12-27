// 실제 Claude API 대신 가짜 서버를 두고, 무엇을 보내고 어떻게 받는지 확인합니다.
import assert from 'node:assert/strict';
import http from 'node:http';
import { test } from 'node:test';

test('AI에게 사진과 형식을 바르게 보내고, 거절·오류를 사용자용 문장으로 바꾼다', async (t) => {
  const requests = [];
  let reply;
  const server = http.createServer(async (req, res) => {
    let body = '';
    for await (const chunk of req) body += chunk;
    requests.push({ url: req.url, headers: req.headers, body: JSON.parse(body) });
    res.writeHead(reply.status ?? 200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(reply.body));
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  process.env.ANTHROPIC_BASE_URL = `http://127.0.0.1:${server.address().port}`;
  t.after(() => { delete process.env.ANTHROPIC_BASE_URL; server.closeAllConnections(); server.close(); });

  const { createAiClient } = await import('../server/features/ai/client.js');
  const ai = createAiClient({ anthropicKey: 'test', aiModel: 'claude-opus-5-6' });
  const message = (value, stop = 'end_turn') => ({
    body: { id: 'm', type: 'message', role: 'assistant', model: 'x', stop_reason: stop, usage: {}, content: value ? [{ type: 'text', text: JSON.stringify(value) }] : [] },
  });
  const input = { photos: [{ kind: 'label', data: Buffer.from('jpeg') }], known: { title: '수련' }, place: '파리' };
  const answer = { confidence: 'unknown', title: null, artist: null, year: null, medium: null, period: null, about: 'a', background: null, features: [], lookFor: ['b'], labelText: null };

  reply = message(answer);
  assert.deepEqual(await ai.describe(input), answer);
  const { url, headers, body } = requests[0];
  assert.match(url, /^\/v1\/messages/);
  assert.match(headers['anthropic-beta'], /server-side-fallback/);
  assert.equal(body.output_config.format.type, 'json_schema');
  assert.equal(body.output_config.format.schema.additionalProperties, false);
  assert.equal(body.messages[0].content[1].source.data, Buffer.from('jpeg').toString('base64'));
  assert.match(body.messages[0].content.at(-1).text, /파리[\s\S]*수련/);

  reply = message(null, 'refusal');
  await assert.rejects(ai.describe(input), { status: 502 });
  reply = message({ kinds: ['art'] });
  await assert.rejects(ai.classify([Buffer.from('1'), Buffer.from('2')]), { status: 502 }, '개수가 다르면 쓰지 않는다');
  reply = { status: 401, body: { type: 'error', error: { type: 'authentication_error', message: 'secret detail' } } };
  await assert.rejects(ai.describe(input), (err) => err.status === 503 && !err.message.includes('secret'));
});
