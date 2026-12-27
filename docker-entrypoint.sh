#!/bin/sh
# 연결된 디스크를 앱 전용 계정이 쓸 수 있게 한 뒤, 관리자 권한을 버리고 앱을 시작합니다.
set -e
umask 077
if [ "$(id -u)" = "0" ]; then
  mkdir -p "$DATA_DIR"
  find "$DATA_DIR" ! -user node ! -name 'lost+found' -exec chown -h node:node {} +
  export HOME=/home/node
  exec setpriv --reuid=node --regid=node --init-groups --no-new-privs "$@"
fi
exec "$@"
