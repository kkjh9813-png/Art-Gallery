import { createApp } from './app.js';
import { loadConfig } from './config.js';

const config = loadConfig();
const app = createApp(config);
app.listen(config.port, () => {
  console.log(`아트 갤러리: http://localhost:${config.port}`);
  if (!config.anthropicKey) console.log('ANTHROPIC_API_KEY가 없어 AI 설명은 꺼져 있습니다.');
  if (config.production && !config.signupCode) console.log('주의: SIGNUP_CODE가 없어 누구나 가입할 수 있습니다.');
});
