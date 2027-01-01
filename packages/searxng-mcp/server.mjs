// Minimalny serwer MCP (stdio, JSON-RPC po linijkach) dla lokalnego SearXNG:
// tools/call searxng_search -> GET /search?format=json. Bez zależności.
// Adres: zmienna środowiskowa SEARXNG_URL (domyślnie http://127.0.0.1:8113).
const BASE = (process.env.SEARXNG_URL || "http://127.0.0.1:8113").replace(/\/+$/, "");

const TOOL = {
	name: "searxng_search",
	description:
		"Wyszukiwanie internetowe przez lokalny SearXNG (meta-szukacz: Google, DuckDuckGo, Brave itd.). Zwraca tytuł, adres URL, fragment treści i silnik każdego wyniku.",
	inputSchema: {
		type: "object",
		properties: {
			query: { type: "string", description: "Zapytanie wyszukiwania" },
			categories: {
				type: "string",
				description: "Kategorie oddzielone przecinkami, np. general, news, it, science",
			},
			language: { type: "string", description: "Kod języka, np. pl, en" },
			time_range: { type: "string", description: "day, week, month lub year" },
			max_results: { type: "number", description: "Maksymalna liczba wyników (1-20, domyślnie 8)" },
		},
		required: ["query"],
	},
};

async function search(args) {
	const query = String(args.query || "").trim();
	if (!query) throw new Error("brak query");
	const params = new URLSearchParams({ q: query, format: "json", pageno: "1" });
	if (args.categories) params.set("categories", String(args.categories));
	if (args.language) params.set("language", String(args.language));
	if (args.time_range) params.set("time_range", String(args.time_range));
	const res = await fetch(`${BASE}/search?${params}`, {
		headers: { accept: "application/json" },
	});
	if (!res.ok) throw new Error(`SearXNG zwrócił HTTP ${res.status}`);
	const data = await res.json();
	const max = Math.max(1, Math.min(Number(args.max_results) || 8, 20));
	const results = (Array.isArray(data.results) ? data.results : []).slice(0, max);
	if (results.length === 0) return `(brak wyników dla: ${query})`;
	return results
		.map((r, i) => {
			const snippet = String(r.content || "").replace(/\s+/g, " ").slice(0, 300);
			const engine = r.engine ? ` [${[].concat(r.engine).join(", ")}]` : "";
			return `${i + 1}. ${r.title || "(bez tytułu)"}\n   ${r.url || ""}\n   ${snippet}${engine}`;
		})
		.join("\n\n");
}

const send = (obj) => process.stdout.write(`${JSON.stringify(obj)}\n`);

async function handle(msg) {
	const { id, method, params } = msg;
	if (method === "initialize") {
		send({
			jsonrpc: "2.0",
			id,
			result: {
				protocolVersion: params?.protocolVersion || "2025-03-26",
				capabilities: { tools: {} },
				serverInfo: { name: "searxng-mcp", version: "0.1.0" },
			},
		});
	} else if (method === "tools/list") {
		send({ jsonrpc: "2.0", id, result: { tools: [TOOL] } });
	} else if (method === "tools/call") {
		try {
			const text = await search(params?.arguments || {});
			send({ jsonrpc: "2.0", id, result: { content: [{ type: "text", text }] } });
		} catch (error) {
			send({
				jsonrpc: "2.0",
				id,
				result: { content: [{ type: "text", text: `Błąd wyszukiwania: ${error.message}` }], isError: true },
			});
		}
	} else if (method === "ping") {
		send({ jsonrpc: "2.0", id, result: {} });
	}
	// Powiadomienia (bez id) nie dostają odpowiedzi.
}

let buffer = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", (chunk) => {
	buffer += chunk;
	let newline;
	while ((newline = buffer.indexOf("\n")) >= 0) {
		const line = buffer.slice(0, newline).trim();
		buffer = buffer.slice(newline + 1);
		if (!line) continue;
		let msg;
		try {
			msg = JSON.parse(line);
		} catch {
			continue;
		}
		handle(msg).catch(() => {});
	}
});