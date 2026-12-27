// 요청 검사와 오류 응답에 쓰는 공통 도구
import { z } from 'zod';

export class HttpError extends Error {
  constructor(status, message, code) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

/** 입력값을 검사하고, 틀리면 400으로 응답합니다. */
export function parse(schema, value) {
  const result = schema.safeParse(value ?? {});
  if (!result.success) {
    const issue = result.error.issues[0];
    throw new HttpError(400, `입력값을 확인해 주세요. (${issue.path.join('.') || '본문'})`);
  }
  return result.data;
}

export const text = (max) => z.string().trim().max(max);
export const id = z.uuid();
const isRealDate = (value) => {
  const date = new Date(`${value.slice(0, 10)}T00:00:00Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().startsWith(value.slice(0, 10));
};
export const dateOnly = z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine(isRealDate);
export const localDateTime = z.string()
  .regex(/^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d:[0-5]\d$/).refine(isRealDate);

export function errorHandler(err, req, res, next) {
  if (res.headersSent) return next(err);
  const status = err.status || 500;
  // 사진 내용이나 개인정보가 로그에 남지 않도록 메시지만 기록합니다.
  if (status >= 500 && !(err instanceof HttpError)) console.error(`[오류] ${req.method} ${req.path}:`, err.message);
  const message = err instanceof HttpError ? err.message
    : status === 413 ? '파일이 너무 큽니다.'
    : status < 500 ? '잘못된 요청입니다.'
    : '서버에 문제가 생겼습니다. 잠시 후 다시 시도해 주세요.';
  res.status(status).json({ error: message, code: err instanceof HttpError ? err.code : undefined });
}
