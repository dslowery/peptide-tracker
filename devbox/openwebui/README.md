# Open WebUI: internet access + browser control on the devbox

There are two separate features here, and they break in different places:

| Capability | What provides it | How the model uses it |
|---|---|---|
| Search the web / read pages | Open WebUI **Web Search** (SearXNG backend) | Automatic when web search is on for the chat |
| Drive a browser: click, fill forms, change settings on sites | **Playwright MCP** server (real Chromium) | The model calls tools, so it must support tool calling and use **Native** function calling |

## Why it keeps "not working"

1. **Env vars are ignored after the first boot.** Open WebUI copies settings into its DB once,
   and from then on the DB wins. Editing `docker-compose`/`docker run` env never takes effect.
   Fixed here with `ENABLE_PERSISTENT_CONFIG=false`. (Alternatively, set it all in Admin Settings.)
2. **SearXNG rejects Open WebUI with a 403** unless `json` is in `search.formats`. Search then
   silently returns nothing and the model says it "can't access the internet".
3. **`localhost` inside the container is not the devbox.** Any tool URL like
   `http://localhost:8000` points at the Open WebUI container itself. Use the compose service
   name (`http://playwright-mcp:8931/mcp`) or `http://host.docker.internal:PORT`.
4. **Tools are registered but not turned on for the model.** Adding a tool server is not enough.
   Each model needs the tool ticked, and the chat must have it enabled.
5. **Function calling is left on "Default".** In that mode the model gets one tool call and
   no multi-step loop, so it can't navigate → fill → submit. Set it to **Native**.
6. **The model can't do tool calling.** Many small/old Ollama models (e.g. llama2, gemma2,
   phi3, most <7B) have no `tools` capability. `diagnose.sh` lists which of yours do.
   Good local choices: `qwen3` (8B+), `qwen2.5` (7B+), `llama3.1`/`3.2`, `mistral-nemo`.

## 1. Deploy (on the devbox)

```bash
git clone -b claude/openwebui-agent-internet-access-ll1c5d https://github.com/dslowery/peptide-tracker.git
cd peptide-tracker/devbox/openwebui
sed -i "s/CHANGE_ME_run_openssl_rand_hex_32/$(openssl rand -hex 32)/" searxng/settings.yml

# Stop the old container (data volume is kept)
docker stop open-webui && docker rm open-webui
docker volume inspect open-webui >/dev/null || docker volume create open-webui
docker compose up -d
```

If Ollama runs on the host (not in Docker), make it listen beyond localhost:
```bash
sudo systemctl edit ollama   # add:  [Service]  Environment="OLLAMA_HOST=0.0.0.0"
sudo systemctl restart ollama
```

## 2. Verify

```bash
bash diagnose.sh
```
Every line should be PASS. Each FAIL message says what to fix.

## 3. One-time UI setup (http://devbox:3000, as admin)

1. **Admin Panel → Settings → External Tools → +**
   - Type: **MCP (Streamable HTTP)**
   - URL: `http://playwright-mcp:8931/mcp`
   - Auth: None → Save. It should list ~20 `browser_*` tools.
   - This needs Open WebUI **v0.6.31 or newer**. On older versions, upgrade (`docker compose pull && docker compose up -d`).
2. **Admin Panel → Settings → Web Search**: confirm it's on, engine = searxng, and the URL is `http://searxng:8080/search?q=<query>`.
3. **Workspace → Models → (each model, e.g. deebo) → Edit**
   - **Tools:** tick the Playwright tool server.
   - **Capabilities:** tick *Web Search*. Under *Default Features*, turn Web Search on so it's on by default.
   - **Advanced Params → Function Calling: `Native`**
   - Save.
4. In a new chat, click **+** / the tools icon under the message box and confirm the Playwright
   tools and Web Search are switched on.

## 4. Test prompts

- *"Search the web for today's top news and summarize it."* → uses web search.
- *"Open https://httpbin.org/forms/post, fill in the customer name 'Test', choose a large pizza, and submit. Tell me what the response page shows."* → uses browser control.

## Safety notes

- Port 8931 is bound to `127.0.0.1` only. Don't expose it to your LAN without auth, because anyone who can reach it can drive the browser.
- The browser runs headless inside a container with no saved logins. For sites that need you to
  be logged in, have the model log in during the chat, or ask Claude to set up a persistent profile volume.
- "Config changes" here means changes made in web UIs through the browser. If you also want
  deebo to change files or settings on the devbox itself (a shell tool), that's a separate,
  higher-risk MCP server. Ask before adding it.
