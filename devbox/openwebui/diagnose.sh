#!/usr/bin/env bash
# Run on the devbox:  bash diagnose.sh
# Checks every link in the chain from Open WebUI to the internet and the browser.
# Paste the output back to Claude if anything fails.

OWUI=${OWUI:-open-webui}
pass(){ printf '  \e[32mPASS\e[0m %s\n' "$*"; }
fail(){ printf '  \e[31mFAIL\e[0m %s\n' "$*"; FAILED=1; }
info(){ printf '\n\e[1m== %s\e[0m\n' "$*"; }
in_owui(){ docker exec "$OWUI" sh -c "$1" 2>&1; }

info "Containers"
docker ps --format '{{.Names}}\t{{.Image}}\t{{.Status}}' | grep -Ei 'webui|searx|playwright|mcpo|ollama' || fail "no matching containers running"
docker ps --format '{{.Names}}' | grep -qx "$OWUI" || { fail "container '$OWUI' not running (set OWUI=<name>)"; exit 1; }
echo "  Open WebUI version: $(in_owui 'python -c "import open_webui,sys;print(open_webui.__version__)" 2>/dev/null || cat /app/package.json | grep \"\\\"version\" | head -1')"

info "1. Can the Open WebUI container reach the internet?"
in_owui 'getent hosts example.com >/dev/null' && pass "DNS works" || fail "DNS fails inside container (check /etc/docker/daemon.json \"dns\", VPN, or firewall)"
code=$(in_owui 'curl -s -o /dev/null -w "%{http_code}" -m 10 https://example.com')
[ "$code" = "200" ] && pass "HTTPS to example.com -> 200" || fail "HTTPS to example.com -> '$code' (proxy/firewall/ufw blocking docker?)"
in_owui 'env | grep -i _proxy' && echo "  (proxy env vars above are set in the container)"

info "2. Web search backend (SearXNG)"
url=$(in_owui 'echo ${SEARXNG_QUERY_URL}')
echo "  SEARXNG_QUERY_URL=${url:-<unset>}"
if [ -n "$url" ]; then
  q=${url/<query>/test}
  code=$(in_owui "curl -s -o /tmp/sx.json -w '%{http_code}' -m 15 '$q&format=json'")
  if [ "$code" = "200" ]; then
    n=$(in_owui "python -c \"import json;print(len(json.load(open('/tmp/sx.json'))['results']))\"")
    [ "${n:-0}" -gt 0 ] && pass "SearXNG JSON returned $n results" || fail "SearXNG answered but 0 results (engines blocked/rate-limited?)"
  elif [ "$code" = "403" ]; then fail "SearXNG 403: add 'json' to search.formats in settings.yml"
  else fail "SearXNG -> '$code' (wrong host/port? container on same docker network?)"; fi
fi

info "3. Settings Open WebUI is ACTUALLY using (database wins over env vars)"
in_owui 'python - <<EOF
import sqlite3, json
db = sqlite3.connect("/app/backend/data/webui.db")
row = db.execute("select data from config order by id desc limit 1").fetchone()
if not row: print("  no config row in DB"); raise SystemExit
c = json.loads(row[0])
rag = c.get("rag", {}); ws = rag.get("web", {}).get("search", {})
print("  web search enabled :", ws.get("enable"))
print("  web search engine  :", ws.get("engine"))
print("  searxng url        :", ws.get("searxng_query_url"))
srv = c.get("tool_server", {}).get("connections", [])
print("  external tool servers:", len(srv))
for s in srv: print("    -", s.get("type","openapi"), s.get("url"), s.get("path",""), "enabled=" + str(s.get("config",{}).get("enable", True)))
EOF'
echo "  persistent config env: $(in_owui 'echo ${ENABLE_PERSISTENT_CONFIG:-true (default: env vars ignored after first boot)}')"

info "4. Browser control (Playwright MCP)"
for u in http://playwright-mcp:8931/mcp http://host.docker.internal:8931/mcp; do
  code=$(in_owui "curl -s -o /dev/null -w '%{http_code}' -m 5 -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    -d '{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},\"clientInfo\":{\"name\":\"diag\",\"version\":\"1\"}}}' $u")
  [ "$code" = "200" ] && { pass "MCP reachable from Open WebUI at $u"; MCP_OK=1; break; } || echo "  $u -> '$code'"
done
[ -n "$MCP_OK" ] || fail "no Playwright MCP reachable from inside Open WebUI (note: 'localhost' inside the container is NOT the devbox)"

info "5. Ollama + which models can call tools"
in_owui 'curl -s -m 5 ${OLLAMA_BASE_URL:-http://host.docker.internal:11434}/api/tags' > /tmp/ollama_tags.json
if grep -q '"models"' /tmp/ollama_tags.json; then
  pass "Ollama reachable"
  base=$(in_owui 'echo ${OLLAMA_BASE_URL:-http://host.docker.internal:11434}')
  for m in $(python3 -c "import json;[print(x['name']) for x in json.load(open('/tmp/ollama_tags.json'))['models']]"); do
    caps=$(in_owui "curl -s -m 10 $base/api/show -d '{\"model\":\"$m\"}'" | python3 -c "import sys,json;print(','.join(json.load(sys.stdin).get('capabilities',[])))" 2>/dev/null)
    case ",$caps," in *,tools,*) echo "  tools OK : $m";; *) echo "  NO TOOLS : $m  (cannot browse/search agentically)";; esac
  done
else
  fail "Ollama not reachable (on host: OLLAMA_HOST=0.0.0.0 in the ollama systemd unit)"
fi

echo
[ -z "$FAILED" ] && echo "Backend chain is healthy. If chats still can't browse, it's the per-model UI settings (README step 3)." \
                 || echo "Fix the FAIL lines above first."
