import { appendFileSync, readFileSync } from "node:fs";
import { join } from "node:path";
import type { Window } from "./core.ts";

type Tokens = { input: number; output: number; cacheRead: number; cacheWrite: number };
type Reply = { provider: string; model: string; usage: Tokens };

// ヘッダーは応答の前にも後にも届く。特定の応答の消費率とみなさず、独立した時系列にする。
export type Observation =
	| { type: "meter"; source: "api" | "headers"; windows: Window[] }
	| ({ type: "reply"; provider: string; model: string; effort: string; estimatedUsd?: number } & Tokens);
type Sample = Observation & { at: number; session: string };

// bridge は pi に金額を 0 と報告する。標準 API 単価 ($/MTok、2026-12-17)
// https://platform.claude.com/docs/en/about-claude/pricing
const PRICES: Record<string, { input: number; output: number; cacheRead: number }> = {
	"claude-opus-5-5": { input: 4, output: 20, cacheRead: 0.20 },
	"claude-fable-5-2": { input: 8, output: 40, cacheRead: 0.20 },
	"claude-sonnet-5-5": { input: 2, output: 10, cacheRead: 0.10 },
};

export function replySample(message: Reply, effort: string): Observation | undefined {
	const { provider, model, usage } = message;
	const { input, output, cacheRead, cacheWrite } = usage;
	if (!(input + output + cacheRead + cacheWrite > 0)) return undefined;
	const rates = PRICES[model];
	// Pi の usage には TTL 別の内訳がない。bridge は 1h、直接利用は 5m と仮定する。
	const writeFactor = provider === "claude-bridge" ? 2 : 1.25;
	const estimatedUsd = rates && ((input + cacheWrite * writeFactor) * rates.input +
		output * rates.output + cacheRead * rates.cacheRead) / 1_000_000;
	return {
		type: "reply", provider, model, effort, input, output, cacheRead, cacheWrite,
		...(Number.isFinite(estimatedUsd) ? { estimatedUsd } : {}),
	};
}

const DAY = 86_400_000;
const FIVE_HOURS = 5 * 3_600_000;

function file(dir: string, at: number): string {
	return join(dir, `usage-claude-${new Date(at).toISOString().slice(0, 10)}.jsonl`);
}

export function appendSample(dir: string, sample: Sample): void {
	appendFileSync(file(dir, sample.at), `${JSON.stringify(sample)}\n`, { mode: 0o600 });
}

/** 直近48時間に観測した5h枠。最初の枠の先頭が切れないよう5時間余分に読む。 */
export function recentHistory(dir: string, now: number): string {
	const since = now - 2 * DAY;
	const samples: Sample[] = [];
	for (let day = Math.floor((since - FIVE_HOURS) / DAY); day <= Math.floor(now / DAY); day++) {
		let data: string;
		try {
			data = readFileSync(file(dir, day * DAY), "utf8");
		} catch (error) {
			if ((error as NodeJS.ErrnoException).code === "ENOENT") continue;
			throw error;
		}
		for (const line of data.split("\n")) {
			if (!line) continue;
			try {
				samples.push(JSON.parse(line));
			} catch {
				// 別セッションが追記中の末尾などは次回読む。
			}
		}
	}
	const windows = new Map<number, number[]>();
	for (const sample of samples.sort((a, b) => a.at - b.at)) {
		if (sample.type !== "meter" || sample.at > now) continue;
		const w = sample.windows.find(w => w.label === "5h");
		if (!w?.resetsAt || sample.at < since || sample.at >= w.resetsAt || sample.at < w.resetsAt - FIVE_HOURS) continue;
		const readings = windows.get(w.resetsAt) ?? [];
		readings.push(w.used);
		windows.set(w.resetsAt, readings);
	}
	const lines: string[] = [];
	for (const [reset, readings] of windows) {
		let count = 0, usd = 0, unknown = 0;
		const models = new Set<string>();
		for (const s of samples) {
			if (s.type !== "reply" || s.at < reset - FIVE_HOURS || s.at >= reset || s.at > now) continue;
			models.add(s.model);
			count++;
			if (s.estimatedUsd === undefined) unknown++;
			else usd += s.estimatedUsd;
		}
		const used = readings.length === 1 ? `${readings[0].toFixed(1)}%` :
			`${readings[0].toFixed(1)}→${readings.at(-1)!.toFixed(1)}%`;
		const cost = unknown ? `単価不明 ${unknown}件` : `約$${usd.toFixed(2)}`;
		lines.push(`${new Date(reset).toLocaleString()} reset  ${used}  ${count}件 ${cost} ${[...models].join(", ")}`);
	}
	return lines.length ? ["Claude 5h (直近48h) 消費率の初回→最終観測 / この端末のpi応答のAPI換算", ...lines].join("\n")
		: "直近48時間にリセット時刻付きの Claude 5h 観測なし";
}
