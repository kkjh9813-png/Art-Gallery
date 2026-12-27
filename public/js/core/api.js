// 서버와 주고받는 모든 통신이 지나가는 곳
export class ApiError extends Error {
  constructor(status, message, code) { super(message); this.status = status; this.code = code; }
}

async function request(method, url, body, type = 'application/json') {
  let res;
  try {
    res = await fetch(`/api${url}`, {
      method,
      headers: { 'X-Art-Gallery': '1', ...(body !== undefined && { 'Content-Type': type }) },
      body: body === undefined ? undefined : body instanceof Blob ? body : JSON.stringify(body),
    });
  } catch {
    throw new ApiError(0, '서버에 연결하지 못했습니다. 인터넷 연결을 확인해 주세요.');
  }
  if (res.ok) return res.status === 204 ? null : res.json();
  const error = await res.json().catch(() => ({}));
  if (res.status === 401 && !url.startsWith('/auth/')) window.dispatchEvent(new Event('signed-out'));
  throw new ApiError(res.status, error.error || '요청을 처리하지 못했습니다.', error.code);
}

export const api = {
  get: (url) => request('GET', url),
  post: (url, body) => request('POST', url, body),
  put: (url, body) => request('PUT', url, body),
  patch: (url, body) => request('PATCH', url, body),
  delete: (url) => request('DELETE', url),
  upload: (url, file) => request('POST', url, file, file.type),
};

export const photoUrl = (photo, size = 'thumb') => `/api/photos/${photo.id}/${size}`;
