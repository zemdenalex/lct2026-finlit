#!/bin/sh
# Deploy lct2026-opros to the VPS. Answers are copied off the container first,
# and the answer count is compared before and after: a deploy must never lose results.
set -e
HOST=root@archifex.space
cd "$(dirname "$0")/.."
ssh $HOST 'set -e; ts=$(date +%F-%H%M%S); cd /opt/lct-opros
  docker compose exec -T opros cat /data/responses.jsonl > /opt/archifex/backups/lct-opros-predeploy-$ts.jsonl
  docker compose exec -T opros cat /data/links.json > /opt/archifex/backups/lct-opros-links-predeploy-$ts.json || true
  echo "backup: /opt/archifex/backups/lct-opros-predeploy-$ts.jsonl ($(wc -l < /opt/archifex/backups/lct-opros-predeploy-$ts.jsonl) lines)"'
count() { ssh $HOST 'k=$(grep ^ITOGI_KEY= /opt/lct-opros/.env | cut -d= -f2); curl -s "http://127.0.0.1:8090/api/review?k=$k" | grep -o "\"consent\"" | wc -l'; }
before=$(count)
tar czf - --exclude=data-t --exclude='*.exe' --exclude=run.log . | ssh $HOST 'cd /opt/lct-opros && tar xzf - && docker compose up -d --build 2>&1 | tail -1'
for i in 1 2 3 4 5 6 7 8 9 10; do ssh $HOST 'curl -sf http://127.0.0.1:8090/health >/dev/null' && break; sleep 2; done
after=$(count)
echo "answers before: $before, after: $after"
[ "$after" -ge "$before" ] || { echo "ANSWERS LOST — restore from the backup above"; exit 1; }
