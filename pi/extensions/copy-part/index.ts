// /copy-part: 最後の応答から、コードブロックや引用だけを選んでクリップボードへコピーする。
// 組み込みの /copy は拡張から上書きできない (同名は衝突の警告になる) ので別名にしている。
// 最後の応答の選び方は組み込みの /copy (AgentSession.getLastAssistantText) に揃える。

import { copyToClipboard } from "@earendil-works/pi-coding-agent";
import type { ExtensionAPI, ExtensionCommandContext } from "@earendil-works/pi-coding-agent";
import { describe, extractParts } from "./parts.ts";

function lastAssistantText(ctx: ExtensionCommandContext): string | undefined {
	const branch = ctx.sessionManager.getBranch();
	for (let i = branch.length - 1; i >= 0; i--) {
		const entry = branch[i];
		if (entry.type !== "message" || entry.message.role !== "assistant") continue;
		const message = entry.message;
		const texts = message.content.filter((c) => c.type === "text").map((c) => c.text);
		// 中断・失敗・ツール呼び出しだけで終わったターンの、文字の無い応答は飛ばす。
		if (message.stopReason !== "stop" && !texts.some((t) => t.trim())) continue;
		return texts.join("").trim() || undefined;
	}
	return undefined;
}

export default function (pi: ExtensionAPI) {
	pi.registerCommand("copy-part", {
		description: "Copy a code block or quote from the last agent message",
		handler: async (_args, ctx) => {
			const text = lastAssistantText(ctx);
			if (!text) {
				ctx.ui.notify("No agent messages to copy yet.", "error");
				return;
			}
			const parts = extractParts(text);
			const options = [
				`1. 全文 [${text.split("\n").length} 行]`,
				...parts.map((p, i) => `${i + 2}. ${describe(p)}`),
			];
			const choice = await ctx.ui.select("コピーする部分", options);
			if (choice === undefined) return;
			const index = options.indexOf(choice);
			const selected = index === 0 ? text : parts[index - 1].text;
			try {
				await copyToClipboard(selected);
				ctx.ui.notify(index === 0 ? "Copied last agent message to clipboard" : "Copied to clipboard", "info");
			} catch (error) {
				ctx.ui.notify(error instanceof Error ? error.message : String(error), "error");
			}
		},
	});
}
