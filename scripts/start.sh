#!/usr/bin/env bash
set -euo pipefail

mkdir -p /app/logs /app/data /run/nginx

export SPRING_DATASOURCE_URL="${SPRING_DATASOURCE_URL:-jdbc:h2:file:/app/data/lottery;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1}"
export SPRING_DATASOURCE_USERNAME="${SPRING_DATASOURCE_USERNAME:-sa}"
export SPRING_DATASOURCE_PASSWORD="${SPRING_DATASOURCE_PASSWORD:-}"
export SPRING_DATASOURCE_DRIVER_CLASS_NAME="${SPRING_DATASOURCE_DRIVER_CLASS_NAME:-org.h2.Driver}"
export SPRING_JPA_DATABASE_PLATFORM="${SPRING_JPA_DATABASE_PLATFORM:-org.hibernate.dialect.H2Dialect}"
export SPRING_JPA_PROPERTIES_HIBERNATE_DIALECT="${SPRING_JPA_PROPERTIES_HIBERNATE_DIALECT:-org.hibernate.dialect.H2Dialect}"
export SPRING_JPA_HIBERNATE_DDL_AUTO="${SPRING_JPA_HIBERNATE_DDL_AUTO:-update}"
export SERVER_PORT="${SERVER_PORT:-8000}"

APP_JAR="${APP_JAR:-/opt/lottery/app.jar}"

java -jar "$APP_JAR" &
backend_pid=$!

shutdown() {
  kill "$backend_pid" 2>/dev/null || true
}
trap shutdown TERM INT

echo "Waiting for lottery backend on port ${SERVER_PORT}..."
for attempt in $(seq 1 60); do
  if curl -fsS "http://127.0.0.1:${SERVER_PORT}/actuator/health" >/dev/null; then
    echo "Lottery backend is ready: http://127.0.0.1:${SERVER_PORT}"
    break
  fi

  if ! kill -0 "$backend_pid" 2>/dev/null; then
    wait "$backend_pid"
    exit $?
  fi

  if [ "$attempt" -eq 60 ]; then
    echo "Backend did not become healthy in time" >&2
    exit 1
  fi

  sleep 2
done

echo "Lottery web UI is ready: http://127.0.0.1:3000"
nginx -g "daemon off;" &
nginx_pid=$!

wait -n "$backend_pid" "$nginx_pid"
exit_code=$?
kill "$backend_pid" "$nginx_pid" 2>/dev/null || true
exit "$exit_code"
