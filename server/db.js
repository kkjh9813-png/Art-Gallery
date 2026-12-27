// 데이터베이스 구조. 모든 표에 user_id가 있고, 모든 조회는 user_id로 제한합니다.
import { DatabaseSync } from 'node:sqlite';
import { HttpError } from './lib/http.js';

const SCHEMA = `
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  wrapped_key BLOB NOT NULL,            -- 사진 암호화 키(마스터 키로 한 번 더 암호화)
  ai_consent INTEGER NOT NULL DEFAULT 0, -- 사진을 AI로 보내도 되는지. 기본은 꺼짐
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL
);
-- 미술관·갤러리·전시장
CREATE TABLE IF NOT EXISTS places (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  country TEXT NOT NULL DEFAULT '',
  city TEXT NOT NULL DEFAULT '',
  lat REAL, lng REAL
);
-- 기간이 정해진 전시회. 반드시 한 장소에 속합니다.
CREATE TABLE IF NOT EXISTS exhibitions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  start_date TEXT, end_date TEXT
);
CREATE TABLE IF NOT EXISTS artworks (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  place_id TEXT REFERENCES places(id) ON DELETE SET NULL,
  exhibition_id TEXT REFERENCES exhibitions(id) ON DELETE SET NULL,
  taken_at TEXT,                        -- 찍은 곳의 현지 시각 YYYY-MM-DDTHH:MM:SS
  title TEXT NOT NULL DEFAULT '',
  artist TEXT NOT NULL DEFAULT '',
  year TEXT NOT NULL DEFAULT '',
  medium TEXT NOT NULL DEFAULT '',
  period TEXT NOT NULL DEFAULT '',
  about TEXT NOT NULL DEFAULT '',       -- 작품 설명
  background TEXT NOT NULL DEFAULT '',  -- 배경 이야기
  features TEXT NOT NULL DEFAULT '[]',  -- 특징 목록(JSON)
  look_for TEXT NOT NULL DEFAULT '[]',  -- 감상 포인트 목록(JSON)
  label_text TEXT NOT NULL DEFAULT '',  -- 명판·캡션에 적힌 글
  note TEXT NOT NULL DEFAULT '',        -- 내 메모
  confidence TEXT NOT NULL DEFAULT '',  -- AI 확신 정도: label | likely | unknown
  edited_fields TEXT NOT NULL DEFAULT '[]' -- 직접 고친 항목. AI가 덮어쓰지 않습니다.
);
CREATE TABLE IF NOT EXISTS photos (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  artwork_id TEXT NOT NULL REFERENCES artworks(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,                   -- art(작품) | label(명판·캡션) | detail(추가 컷)
  taken_at TEXT,
  time_source TEXT NOT NULL,            -- exif(촬영 정보) | file(파일 날짜) | none
  width INTEGER NOT NULL, height INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS ai_usage (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  count INTEGER NOT NULL,
  PRIMARY KEY (user_id, day)
);
CREATE INDEX IF NOT EXISTS idx_places_user ON places(user_id);
CREATE INDEX IF NOT EXISTS idx_exhibitions_user ON exhibitions(user_id);
CREATE INDEX IF NOT EXISTS idx_artworks_user ON artworks(user_id);
CREATE INDEX IF NOT EXISTS idx_photos_user ON photos(user_id);
CREATE INDEX IF NOT EXISTS idx_photos_artwork ON photos(artwork_id);
`;

const TABLES = new Set(['places', 'exhibitions', 'artworks', 'photos']);

export function openDb(file) {
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA secure_delete = ON;');
  db.exec(SCHEMA);
  return db;
}

/**
 * 내 것인 행만 돌려줍니다. 남의 것이면 "없음"과 똑같이 404라서
 * 그 자료가 존재하는지조차 알 수 없습니다.
 */
export function getOwned(db, table, id, userId) {
  if (!TABLES.has(table)) throw new Error(`알 수 없는 표: ${table}`);
  const row = db.prepare(`SELECT * FROM ${table} WHERE id = ? AND user_id = ?`).get(String(id), userId);
  if (!row) throw new HttpError(404, '찾을 수 없습니다.');
  return row;
}

/** 내 것인 행의 일부 열만 고칩니다. 열 이름은 반드시 코드에서 정한 값이어야 합니다. */
export function updateOwned(db, table, id, userId, columns) {
  if (!TABLES.has(table)) throw new Error(`알 수 없는 표: ${table}`);
  const names = Object.keys(columns);
  if (!names.length) return;
  db.prepare(`UPDATE ${table} SET ${names.map((n) => `${n} = ?`).join(', ')} WHERE id = ? AND user_id = ?`)
    .run(...Object.values(columns), id, userId);
}
