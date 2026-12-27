// Claude API 호출. 사진은 이 파일을 통해서만 외부(Anthropic)로 나갑니다.
import Anthropic from '@anthropic-ai/sdk';
import { betaZodOutputFormat } from '@anthropic-ai/sdk/helpers/beta/zod';
import { HttpError } from '../../lib/http.js';
import { CLASSIFY_SYSTEM, ClassifyResult, DESCRIBE_SYSTEM, DescribeResult } from './prompts.js';

const image = (buffer) => ({
  type: 'image',
  source: { type: 'base64', media_type: 'image/jpeg', data: buffer.toString('base64') },
});

export function createAiClient(config) {
  const anthropic = new Anthropic({ apiKey: config.anthropicKey });

  async function ask({ system, content, schema, effort }) {
    let response;
    try {
      response = await anthropic.beta.messages.create({
        model: config.aiModel,
        max_tokens: 16000,
        // 안전 필터가 잘못 걸리면 같은 요청을 다른 모델이 이어서 처리합니다.
        betas: ['server-side-fallback-2026-07-01'],
        fallbacks: 'default',
        system,
        messages: [{ role: 'user', content }],
        output_config: { effort, format: betaZodOutputFormat(schema) },
      });
    } catch (err) {
      if (err instanceof Anthropic.AuthenticationError) throw new HttpError(503, 'AI 키가 올바르지 않습니다. 서버 설정을 확인해 주세요.');
      if (err instanceof Anthropic.RateLimitError) throw new HttpError(503, 'AI 사용량이 많습니다. 잠시 후 다시 시도해 주세요.');
      if (err instanceof Anthropic.APIConnectionError) throw new HttpError(502, 'AI 서버에 연결하지 못했습니다.');
      if (err instanceof Anthropic.APIError) {
        console.error('[AI 오류]', err.status, err.requestID);
        throw new HttpError(502, 'AI 설명을 만들지 못했습니다.');
      }
      throw err;
    }
    if (response.stop_reason !== 'end_turn') throw new HttpError(502, 'AI가 이 사진을 설명하지 못했습니다. 다시 시도해 주세요.');
    try {
      return schema.parse(JSON.parse(response.content.findLast((block) => block.type === 'text').text));
    } catch {
      throw new HttpError(502, 'AI 답변을 읽지 못했습니다. 다시 시도해 주세요.');
    }
  }

  return {
    /** @param {{photos: {kind: string, data: Buffer}[], known: object, place: string}} input */
    describe({ photos, known, place }) {
      const names = { art: '작품 사진', label: '명판·캡션 사진', detail: '같은 작품의 추가 사진' };
      const content = photos.flatMap((p) => [{ type: 'text', text: names[p.kind] }, image(p.data)]);
      content.push({
        type: 'text',
        text: `본 곳: ${place || '모름'}\n관람객이 직접 입력한 정보: ${JSON.stringify(known)}\n이 작품을 설명해 주세요.`,
      });
      return ask({ system: DESCRIBE_SYSTEM, content, schema: DescribeResult, effort: 'medium' });
    },
    async classify(buffers) {
      const content = buffers.flatMap((data, i) => [{ type: 'text', text: `사진 ${i + 1}` }, image(data)]);
      const { kinds } = await ask({ system: CLASSIFY_SYSTEM, content, schema: ClassifyResult, effort: 'low' });
      if (kinds.length !== buffers.length) throw new HttpError(502, '자동 분류에 실패했습니다. 직접 골라 주세요.');
      return kinds;
    },
  };
}
