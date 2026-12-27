#!/usr/bin/env bash
# Start one review model image without any network and check that it answers a question as JSON.
#
# Usage: check-review-model.sh <image>
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: $(basename "$0") <image>" >&2; exit 2; }
id=$(docker run -d --network none --read-only --tmpfs /tmp:size=64m --cap-drop ALL --security-opt no-new-privileges:true "$1")
trap 'docker rm -f "$id" >/dev/null' EXIT
i=0
until docker exec "$id" curl -fsS http://127.0.0.1:8080/health >/dev/null 2>&1; do
  i=$((i + 1))
  if [ "$i" -gt 150 ] || [ "$(docker inspect -f '{{.State.Running}}' "$id")" != true ]; then
    docker logs --tail 30 "$id" >&2
    echo "$1 did not start" >&2
    exit 1
  fi
  sleep 2
done
question='{"temperature":0,"seed":1,"max_tokens":100,"chat_template_kwargs":{"enable_thinking":false},
"messages":[{"role":"system","content":"Is the guest satisfied with the wifi? Answer with JSON."},{"role":"user","content":"The wifi did not work at all."}],
"response_format":{"type":"json_schema","json_schema":{"name":"answer","strict":true,"schema":{"type":"object","additionalProperties":false,"required":["satisfied"],"properties":{"satisfied":{"type":"boolean"}}}}}}'
answer=$(docker exec "$id" curl -fsS -m 120 -H 'Content-Type: application/json' -d "$question" http://127.0.0.1:8080/v1/chat/completions \
  | jq -r '.choices[0].message.content | fromjson | .satisfied')
[ "$answer" = false ] || { echo "$1 answered '$answer' instead of 'false'" >&2; exit 1; }
echo "$1 works"
