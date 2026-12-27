import { createApp } from './app.js';
import { loadConfig } from './config.js';

const config = loadConfig();
const app = createApp(config);
const server = app.listen(config.port, '0.0.0.0', () => {
  console.log(`아트 갤러리: http://localhost:${config.port}`);
  if (!config.anthropicKey) console.log('ANTHROPIC_API_KEY가 없어 AI 설명은 꺼져 있습니다.');
  if (config.production && !config.signupCode) console.log('주의: SIGNUP_CODE가 없어 누구나 가입할 수 있습니다.');
});

// 새 버전을 배포할 때 하던 저장을 마치고 끝냅니다.
for (const signal of ['SIGTERM', 'SIGINT']) {
  process.once(signal, () => {
    server.close(() => {
      app.locals.context.db.close();
      process.exit(0);
    });
    server.closeIdleConnections();
    setTimeout(() => process.exit(1), 25_000).unref();
  });
}
