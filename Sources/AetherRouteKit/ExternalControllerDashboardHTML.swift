import Foundation

/// Self-contained, zero-CDN local single-page dashboard served directly by
/// `ExternalControllerServer` at `GET /ui`.
///
/// Security invariants:
/// - Never embeds the controller Bearer secret in HTML.
/// - Zero external network requests (no CDN scripts/fonts/CSS), eliminating
///   HTTPS->HTTP mixed-content warnings and secret leakage to third-party hosts.
/// - Stores an entered secret only in `sessionStorage` for the current browser tab.
public enum ExternalControllerDashboardHTML {
    public static let cspHeaderValue =
        "default-src 'self' 'unsafe-inline'; connect-src 'self' ws: wss:; img-src 'self' data:; frame-ancestors 'none'"

    public static let document: String = """
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>AetherRoute Local Dashboard</title>
      <style>
        :root {
          --bg: #f5f5f7;
          --card: #ffffff;
          --border: #d2d2d7;
          --text: #1d1d1f;
          --muted: #6e6e73;
          --accent: #0071e3;
          --ok: #1d8f4e;
          --warn: #c77700;
          --err: #d70015;
          --mono: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
        }
        @media (prefers-color-scheme: dark) {
          :root {
            --bg: #111216;
            --card: #1c1e24;
            --border: #2f333d;
            --text: #f5f5f7;
            --muted: #9a9da6;
            --accent: #2997ff;
            --ok: #30d158;
            --warn: #ff9f0a;
            --err: #ff453a;
          }
        }
        * { box-sizing: border-box; }
        body {
          margin: 0;
          font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", sans-serif;
          background: var(--bg);
          color: var(--text);
          line-height: 1.45;
        }
        header {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          justify-content: space-between;
          gap: 12px;
          padding: 14px 20px;
          background: var(--card);
          border-bottom: 1px solid var(--border);
          position: sticky;
          top: 0;
          z-index: 10;
        }
        .brand { font-weight: 700; font-size: 16px; display: flex; align-items: center; gap: 10px; }
        .badge {
          font-size: 11px;
          font-weight: 600;
          padding: 2px 8px;
          border-radius: 999px;
          background: rgba(0,113,227,0.14);
          color: var(--accent);
        }
        .controls { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
        button, select, input {
          font: inherit;
          font-size: 13px;
          border-radius: 8px;
          border: 1px solid var(--border);
          background: var(--card);
          color: var(--text);
          padding: 6px 10px;
        }
        button { cursor: pointer; font-weight: 500; }
        button.primary { background: var(--accent); color: #fff; border-color: var(--accent); }
        button.active { background: var(--accent); color: #fff; border-color: var(--accent); }
        button.danger { color: var(--err); border-color: rgba(215,0,21,0.35); }
        nav {
          display: flex;
          gap: 6px;
          padding: 10px 20px;
          background: var(--card);
          border-bottom: 1px solid var(--border);
          overflow-x: auto;
        }
        main { max-width: 1220px; margin: 18px auto; padding: 0 20px 32px; }
        .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 12px; }
        .card {
          background: var(--card);
          border: 1px solid var(--border);
          border-radius: 12px;
          padding: 14px 16px;
          margin-bottom: 14px;
        }
        .card h3 { margin: 0 0 10px; font-size: 14px; }
        .muted { color: var(--muted); font-size: 12px; }
        .mono { font-family: var(--mono); font-size: 12px; }
        .node-btn {
          width: 100%;
          text-align: left;
          display: flex;
          justify-content: space-between;
          align-items: center;
          padding: 8px 10px;
        }
        .node-btn.selected { border-color: var(--accent); background: rgba(0,113,227,0.12); }
        table { width: 100%; border-collapse: collapse; font-size: 12px; }
        th, td { text-align: left; padding: 8px 10px; border-bottom: 1px solid var(--border); }
        th { color: var(--muted); font-weight: 600; }
        .log-box {
          background: var(--bg);
          border: 1px solid var(--border);
          border-radius: 8px;
          padding: 10px;
          max-height: 440px;
          overflow: auto;
          font-family: var(--mono);
          font-size: 12px;
          white-space: pre-wrap;
        }
        .lvl-error { color: var(--err); font-weight: 600; }
        .lvl-warning, .lvl-warn { color: var(--warn); font-weight: 600; }
        .lvl-info { color: var(--accent); }
        .hidden { display: none !important; }
        .row { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
        .stat-val { font-size: 20px; font-weight: 700; font-variant-numeric: tabular-nums; }
      </style>
    </head>
    <body>
      <header>
        <div class="brand">
          <span>AetherRoute</span>
          <span id="versionBadge" class="badge">Local UI</span>
          <span id="engineBadge" class="badge">—</span>
        </div>
        <div class="controls">
          <div class="row" id="modeButtons">
            <button data-mode="rule">Rule</button>
            <button data-mode="global">Global</button>
            <button data-mode="direct">Direct</button>
          </div>
          <input id="secretInput" type="password" placeholder="Controller Secret (optional)" size="22">
          <button id="saveSecretBtn" class="primary">Authenticate</button>
          <button id="refreshBtn">Refresh</button>
        </div>
      </header>
      <nav>
        <button class="tab-btn active" data-tab="overview">Overview</button>
        <button class="tab-btn" data-tab="proxies">Proxies</button>
        <button class="tab-btn" data-tab="connections">Connections</button>
        <button class="tab-btn" data-tab="rules">Rules &amp; Providers</button>
        <button class="tab-btn" data-tab="dns">DNS Tools</button>
        <button class="tab-btn" data-tab="logs">Live Logs</button>
      </nav>
      <main>
        <div id="authNotice" class="card hidden">
          <strong>Authentication required</strong>
          <p class="muted">Enter your External Controller Bearer secret above and click Authenticate. The secret stays in this tab's sessionStorage only.</p>
        </div>
        <section id="tab-overview">
          <div class="grid">
            <div class="card"><div class="muted">Routing Mode</div><div id="statMode" class="stat-val">—</div></div>
            <div class="card"><div class="muted">Download / Upload Total</div><div id="statTraffic" class="stat-val">—</div></div>
            <div class="card"><div class="muted">Active Connections</div><div id="statConns" class="stat-val">0</div></div>
            <div class="card"><div class="muted">Memory</div><div id="statMem" class="stat-val">—</div></div>
          </div>
          <div class="card">
            <h3>Active Configuration</h3>
            <pre id="configsPre" class="mono muted">Loading…</pre>
          </div>
        </section>
        <section id="tab-proxies" class="hidden">
          <div id="proxiesContainer"></div>
        </section>
        <section id="tab-connections" class="hidden">
          <div class="card">
            <div class="row" style="justify-content:space-between;margin-bottom:10px;">
              <input id="connFilter" type="search" placeholder="Filter host, rule, process…">
              <button id="closeAllConnsBtn" class="danger">Close All Connections</button>
            </div>
            <table>
              <thead><tr><th>Destination</th><th>Network</th><th>Rule</th><th>Chain</th><th>Traffic</th><th>Action</th></tr></thead>
              <tbody id="connectionsBody"></tbody>
            </table>
          </div>
        </section>
        <section id="tab-rules" class="hidden">
          <div class="card">
            <h3>Providers</h3>
            <pre id="providersPre" class="mono muted">Loading…</pre>
          </div>
          <div class="card">
            <h3>Routing Rules (<span id="rulesCount">0</span>)</h3>
            <div style="max-height:420px;overflow:auto;">
              <table>
                <thead><tr><th>Type</th><th>Payload</th><th>Target</th></tr></thead>
                <tbody id="rulesBody"></tbody>
              </table>
            </div>
          </div>
        </section>
        <section id="tab-dns" class="hidden">
          <div class="card">
            <h3>DNS Query &amp; Cache</h3>
            <div class="row" style="margin-bottom:10px;">
              <input id="dnsName" placeholder="example.com" value="example.com">
              <select id="dnsType"><option>A</option><option>AAAA</option><option>CNAME</option><option>TXT</option></select>
              <button id="dnsQueryBtn" class="primary">Query</button>
              <button id="flushDnsBtn">Flush DNS Cache</button>
              <button id="flushFakeIpBtn">Flush Fake-IP Cache</button>
            </div>
            <pre id="dnsOutput" class="mono muted"></pre>
          </div>
        </section>
        <section id="tab-logs" class="hidden">
          <div class="card">
            <div class="row" style="justify-content:space-between;margin-bottom:10px;">
              <div class="row">
                <select id="logLevelFilter">
                  <option value="">All Levels</option>
                  <option value="debug">DEBUG</option>
                  <option value="info">INFO</option>
                  <option value="warning">WARN</option>
                  <option value="error">ERROR</option>
                </select>
                <button id="pauseLogsBtn">Pause</button>
                <button id="clearLogsBtn">Clear</button>
              </div>
              <span class="muted">Auto-refreshing every 2s</span>
            </div>
            <div id="logsBox" class="log-box"></div>
          </div>
        </section>
      </main>
      <script>
        (function() {
          const SECRET_KEY = "aetherroute.controller.secret";
          let activeTab = "overview";
          let logsPaused = false;
          const secretInput = document.getElementById("secretInput");
          secretInput.value = sessionStorage.getItem(SECRET_KEY) || "";

          function authHeaders() {
            const token = (sessionStorage.getItem(SECRET_KEY) || "").trim();
            return token ? { "Authorization": "Bearer " + token } : {};
          }

          async function api(method, path, body) {
            const headers = Object.assign({}, authHeaders());
            if (body !== undefined) headers["Content-Type"] = "application/json";
            const res = await fetch(path, {
              method,
              headers,
              body: body !== undefined ? JSON.stringify(body) : undefined
            });
            if (res.status === 401) {
              document.getElementById("authNotice").classList.remove("hidden");
              throw new Error("Unauthorized");
            }
            document.getElementById("authNotice").classList.add("hidden");
            if (res.status === 204) return null;
            return await res.json();
          }

          function fmtBytes(n) {
            if (!n || n < 1024) return (n || 0) + " B";
            const units = ["KB","MB","GB","TB"];
            let v = n / 1024, i = 0;
            while (v >= 1024 && i < units.length - 1) { v /= 1024; i++; }
            return v.toFixed(1) + " " + units[i];
          }

          async function refreshOverview() {
            const [ver, cfg, conns, eng] = await Promise.all([
              api("GET", "/version"),
              api("GET", "/configs"),
              api("GET", "/connections"),
              api("GET", "/aether/engine").catch(() => null)
            ]);
            document.getElementById("versionBadge").textContent = "v" + (ver.version || "3.6.0");
            document.getElementById("engineBadge").textContent = eng ? eng.engine : (cfg.tun && cfg.tun.enable ? "tun" : "proxy");
            document.getElementById("statMode").textContent = (cfg.mode || "rule").toUpperCase();
            document.getElementById("statTraffic").textContent = fmtBytes(conns.downloadTotal) + " / " + fmtBytes(conns.uploadTotal);
            document.getElementById("statConns").textContent = String((conns.connections || []).length);
            document.getElementById("statMem").textContent = fmtBytes(conns.memory || 0);
            document.getElementById("configsPre").textContent = JSON.stringify(cfg, null, 2);
            document.querySelectorAll("#modeButtons button").forEach(btn => {
              btn.classList.toggle("active", btn.dataset.mode === (cfg.mode || "rule").toLowerCase());
            });
          }

          async function refreshProxies() {
            const data = await api("GET", "/group");
            const container = document.getElementById("proxiesContainer");
            container.innerHTML = "";
            for (const group of (data.proxies || [])) {
              const card = document.createElement("div");
              card.className = "card";
              const header = document.createElement("div");
              header.className = "row";
              header.style.justifyContent = "space-between";
              header.style.marginBottom = "10px";
              const title = document.createElement("strong");
              title.textContent = group.name + " (" + group.type + ") — " + (group.now || "—");
              const testBtn = document.createElement("button");
              testBtn.textContent = "Test Group Delay";
              testBtn.onclick = async () => {
                testBtn.disabled = true;
                try {
                  await api("GET", "/group/" + encodeURIComponent(group.name) + "/delay?timeout=5000");
                  await refreshProxies();
                } finally { testBtn.disabled = false; }
              };
              header.append(title, testBtn);
              card.append(header);

              const grid = document.createElement("div");
              grid.className = "grid";
              for (const member of (group.all || [])) {
                const btn = document.createElement("button");
                btn.className = "node-btn" + (member === group.now ? " selected" : "");
                btn.textContent = member;
                btn.onclick = async () => {
                  await api("PUT", "/proxies/" + encodeURIComponent(group.name), { name: member });
                  await refreshProxies();
                };
                grid.append(btn);
              }
              card.append(grid);
              container.append(card);
            }
          }

          async function refreshConnections() {
            const data = await api("GET", "/connections");
            const q = (document.getElementById("connFilter").value || "").toLowerCase();
            const tbody = document.getElementById("connectionsBody");
            tbody.innerHTML = "";
            for (const c of (data.connections || [])) {
              const dest = (c.metadata.host || c.metadata.destinationIP) + ":" + c.metadata.destinationPort;
              const hay = (dest + " " + c.rule + " " + c.chains.join(" ") + " " + c.metadata.processPath).toLowerCase();
              if (q && !hay.includes(q)) continue;
              const tr = document.createElement("tr");
              const td1 = document.createElement("td"); td1.className = "mono"; td1.textContent = dest;
              const td2 = document.createElement("td"); td2.textContent = c.metadata.type;
              const td3 = document.createElement("td"); td3.textContent = c.rule;
              const td4 = document.createElement("td"); td4.textContent = c.chains.join(" → ");
              const td5 = document.createElement("td"); td5.className = "mono"; td5.textContent = "↓" + fmtBytes(c.download) + " ↑" + fmtBytes(c.upload);
              const td6 = document.createElement("td");
              const closeBtn = document.createElement("button");
              closeBtn.className = "danger";
              closeBtn.textContent = "Close";
              closeBtn.onclick = async () => {
                await api("DELETE", "/connections/" + encodeURIComponent(c.id));
                await refreshConnections();
              };
              td6.append(closeBtn);
              tr.append(td1, td2, td3, td4, td5, td6);
              tbody.append(tr);
            }
          }

          async function refreshRules() {
            const [rulesRes, ppRes, rpRes] = await Promise.all([
              api("GET", "/rules"),
              api("GET", "/providers/proxies"),
              api("GET", "/providers/rules")
            ]);
            document.getElementById("providersPre").textContent = JSON.stringify({ proxyProviders: ppRes.providers, ruleProviders: rpRes.providers }, null, 2);
            const rules = rulesRes.rules || [];
            document.getElementById("rulesCount").textContent = String(rules.length);
            const tbody = document.getElementById("rulesBody");
            tbody.innerHTML = "";
            for (const r of rules.slice(0, 500)) {
              const tr = document.createElement("tr");
              const t1 = document.createElement("td"); t1.textContent = r.type;
              const t2 = document.createElement("td"); t2.className = "mono"; t2.textContent = r.payload;
              const t3 = document.createElement("td"); t3.textContent = r.proxy;
              tr.append(t1, t2, t3);
              tbody.append(tr);
            }
          }

          async function refreshLogs() {
            if (logsPaused) return;
            const level = document.getElementById("logLevelFilter").value;
            const query = level ? ("?level=" + encodeURIComponent(level) + "&limit=150") : "?limit=150";
            const data = await api("GET", "/aether/logs" + query);
            const box = document.getElementById("logsBox");
            box.innerHTML = "";
            for (const entry of (data.logs || [])) {
              const line = document.createElement("div");
              const lvl = document.createElement("span");
              lvl.className = "lvl-" + (entry.type || "info").toLowerCase();
              lvl.textContent = "[" + (entry.type || "info").toUpperCase() + "] ";
              line.append(lvl, document.createTextNode(entry.payload || ""));
              box.append(line);
            }
            box.scrollTop = box.scrollHeight;
          }

          async function refreshCurrentTab() {
            try {
              if (activeTab === "overview") await refreshOverview();
              else if (activeTab === "proxies") await refreshProxies();
              else if (activeTab === "connections") await refreshConnections();
              else if (activeTab === "rules") await refreshRules();
              else if (activeTab === "logs") await refreshLogs();
            } catch (_) {}
          }

          document.getElementById("saveSecretBtn").onclick = () => {
            sessionStorage.setItem(SECRET_KEY, secretInput.value);
            refreshCurrentTab();
          };
          document.getElementById("refreshBtn").onclick = refreshCurrentTab;
          document.querySelectorAll("#modeButtons button").forEach(btn => {
            btn.onclick = async () => {
              await api("PATCH", "/configs", { mode: btn.dataset.mode });
              await refreshOverview();
            };
          });
          document.querySelectorAll(".tab-btn").forEach(btn => {
            btn.onclick = () => {
              activeTab = btn.dataset.tab;
              document.querySelectorAll(".tab-btn").forEach(b => b.classList.toggle("active", b === btn));
              document.querySelectorAll("main > section").forEach(s => s.classList.toggle("hidden", s.id !== "tab-" + activeTab));
              refreshCurrentTab();
            };
          });
          document.getElementById("connFilter").oninput = () => refreshConnections();
          document.getElementById("closeAllConnsBtn").onclick = async () => {
            await api("DELETE", "/connections");
            await refreshConnections();
          };
          document.getElementById("dnsQueryBtn").onclick = async () => {
            const name = document.getElementById("dnsName").value.trim();
            const type = document.getElementById("dnsType").value;
            const out = await api("GET", "/dns/query?name=" + encodeURIComponent(name) + "&type=" + encodeURIComponent(type));
            document.getElementById("dnsOutput").textContent = JSON.stringify(out, null, 2);
          };
          document.getElementById("flushDnsBtn").onclick = async () => {
            await api("POST", "/cache/dns/flush");
            document.getElementById("dnsOutput").textContent = "DNS cache flushed.";
          };
          document.getElementById("flushFakeIpBtn").onclick = async () => {
            await api("POST", "/cache/fakeip/flush");
            document.getElementById("dnsOutput").textContent = "Fake-IP cache flushed.";
          };
          document.getElementById("pauseLogsBtn").onclick = (e) => {
            logsPaused = !logsPaused;
            e.target.textContent = logsPaused ? "Resume" : "Pause";
          };
          document.getElementById("clearLogsBtn").onclick = () => {
            document.getElementById("logsBox").innerHTML = "";
          };
          document.getElementById("logLevelFilter").onchange = () => refreshLogs();

          refreshCurrentTab();
          setInterval(() => {
            if (activeTab === "overview" || activeTab === "connections" || activeTab === "logs") {
              refreshCurrentTab();
            }
          }, 2000);
        })();
      </script>
    </body>
    </html>
    """
}
