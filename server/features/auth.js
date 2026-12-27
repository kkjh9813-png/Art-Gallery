// 가입 · 로그인 · 계정 관리
import crypto from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { HttpError, parse } from '../lib/http.js';
import { createUserKey } from '../security/crypto.js';
import { DUMMY_HASH, hashPassword, verifyPassword } from '../security/passwords.js';
import { createRateLimiter } from '../security/rate-limit.js';

const email = z.string().trim().toLowerCase().max(254).pipe(z.email());
const newPassword = z.string().min(10).max(200);
const anyPassword = z.string().min(1).max(200);

export function authRoutes({ db, config, sessions, photoStore }) {
  const router = Router();
  const perAccount = createRateLimiter({ max: 8, windowMs: 15 * 60_000 });
  // 공격자가 IP를 바꿔 가며 한 계정을 노리는 경우를 막습니다.
  const perEmail = createRateLimiter({ max: 30, windowMs: 15 * 60_000 });
  const perIp = createRateLimiter({ max: 40, windowMs: 15 * 60_000 });

  const profile = (user) => ({
    email: user.email,
    aiConsent: Boolean(user.ai_consent),
    aiAvailable: config.aiAvailable,
  });
  const confirmPassword = async (user, password) => {
    perAccount.check(`confirm:${user.id}`);
    if (!(await verifyPassword(password, user.password_hash))) throw new HttpError(403, '비밀번호가 맞지 않습니다.');
    perAccount.clear(`confirm:${user.id}`);
  };

  router.get('/signup-info', (req, res) => res.json({ codeRequired: Boolean(config.signupCode) }));

  router.post('/signup', async (req, res) => {
    perIp.check(req.ip);
    const body = parse(z.object({ email, password: newPassword, code: z.string().max(200).default('') }), req.body);
    const digest = (value) => crypto.createHash('sha256').update(value).digest();
    if (config.signupCode && !crypto.timingSafeEqual(digest(body.code), digest(config.signupCode))) {
      throw new HttpError(403, '가입 코드가 맞지 않습니다.');
    }
    const userId = crypto.randomUUID();
    const hash = await hashPassword(body.password);
    const result = db.prepare(
      'INSERT OR IGNORE INTO users (id, email, password_hash, wrapped_key, created_at) VALUES (?, ?, ?, ?, ?)',
    ).run(userId, body.email, hash, createUserKey(config.masterKey, userId), Date.now());
    if (!result.changes) throw new HttpError(409, '이미 가입된 이메일입니다.');
    sessions.start(res, userId);
    res.status(201).json(profile({ email: body.email, ai_consent: 0 }));
  });

  router.post('/login', async (req, res) => {
    perIp.check(req.ip);
    const body = parse(z.object({ email, password: anyPassword }), req.body);
    const limitKey = `${req.ip}|${body.email}`;
    perAccount.check(limitKey);
    perEmail.check(body.email);
    const user = db.prepare('SELECT * FROM users WHERE email = ?').get(body.email);
    const ok = await verifyPassword(body.password, user?.password_hash ?? DUMMY_HASH);
    if (!user || !ok) throw new HttpError(401, '이메일 또는 비밀번호가 맞지 않습니다.');
    perAccount.clear(limitKey);
    perEmail.clear(body.email);
    sessions.start(res, user.id);
    res.json(profile(user));
  });

  router.post('/logout', (req, res) => {
    sessions.end(req, res);
    res.status(204).end();
  });

  router.get('/me', sessions.requireUser, (req, res) => res.json(profile(req.user)));

  router.patch('/me', sessions.requireUser, (req, res) => {
    const { aiConsent } = parse(z.object({ aiConsent: z.boolean() }), req.body);
    db.prepare('UPDATE users SET ai_consent = ? WHERE id = ?').run(Number(aiConsent), req.user.id);
    res.json(profile({ ...req.user, ai_consent: aiConsent }));
  });

  router.post('/password', sessions.requireUser, async (req, res) => {
    const body = parse(z.object({ current: anyPassword, next: newPassword }), req.body);
    await confirmPassword(req.user, body.current);
    db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').run(await hashPassword(body.next), req.user.id);
    sessions.endAll(req.user.id); // 다른 기기는 모두 로그아웃
    sessions.start(res, req.user.id);
    res.status(204).end();
  });

  router.post('/delete-account', sessions.requireUser, async (req, res) => {
    const { password } = parse(z.object({ password: anyPassword }), req.body);
    await confirmPassword(req.user, password);
    await photoStore.removeUser(req.user.id);
    db.prepare('DELETE FROM users WHERE id = ?').run(req.user.id); // 나머지 자료도 함께 지워집니다.
    sessions.end(req, res);
    res.status(204).end();
  });

  return router;
}
