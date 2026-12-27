// 사진 파일 저장소. 디스크에는 암호화된 상태로만 저장합니다.
import fs from 'node:fs/promises';
import path from 'node:path';
import sharp from 'sharp';
import { HttpError } from '../lib/http.js';
import { decrypt, encrypt, openUserKey } from '../security/crypto.js';

// 메모리가 작은 서버(512MB)에서도 큰 사진을 처리할 수 있게 합니다.
sharp.concurrency(1);
sharp.cache(false);

export const SIZES = ['full', 'thumb'];

export function createPhotoStore(config) {
  const userDir = (userId) => path.join(config.photoDir, userId);
  const file = (userId, photoId, size) => path.join(userDir(userId), `${photoId}.${size}`);

  return {
    async save(user, photoId, input) {
      let full; let thumb;
      try {
        const { format } = await sharp(input).metadata();
        if (!['jpeg', 'png', 'webp'].includes(format)) throw new Error('format');
        // 새로 인코딩하면 위치·기기 정보 등 숨은 정보가 모두 사라집니다.
        full = await sharp(input).rotate()
          .resize(2560, 2560, { fit: 'inside', withoutEnlargement: true })
          .flatten({ background: '#fff' }).jpeg({ quality: 88 }).toBuffer({ resolveWithObject: true });
        thumb = await sharp(full.data).resize(600, 600, { fit: 'inside', withoutEnlargement: true })
          .jpeg({ quality: 78 }).toBuffer();
      } catch {
        throw new HttpError(415, '읽을 수 없는 사진입니다. JPG, PNG, WebP 파일을 사용해 주세요.');
      }
      const key = openUserKey(config.masterKey, user);
      await fs.mkdir(userDir(user.id), { recursive: true, mode: 0o700 });
      for (const [size, data] of [['full', full.data], ['thumb', thumb]]) {
        await fs.writeFile(file(user.id, photoId, size), encrypt(key, data, `${photoId}.${size}`), { mode: 0o600 });
      }
      return { width: full.info.width, height: full.info.height };
    },
    async read(user, photoId, size) {
      const key = openUserKey(config.masterKey, user);
      return decrypt(key, await fs.readFile(file(user.id, photoId, size)), `${photoId}.${size}`);
    },
    async remove(userId, photoId) {
      await Promise.all(SIZES.map((size) => fs.rm(file(userId, photoId, size), { force: true })));
    },
    async removeUser(userId) {
      await fs.rm(userDir(userId), { recursive: true, force: true });
    },
  };
}
