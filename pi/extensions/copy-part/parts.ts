// 応答の Markdown から、コピーの候補 (コードブロックと引用) を取り出す。
// pi の実行時の依存を持たないので、単体で node --test から読める。

export type Part = { kind: "code"; lang: string; text: string } | { kind: "quote"; text: string };

const FENCE = /^(\s*)(`{3,}|~{3,})(.*)$/;
const QUOTE = /^\s{0,3}>/;

/**
 * フェンスで囲まれたコードブロックと、連続する引用 (`>` の行) を出てくる順に返す。
 * 引用の中のコードブロックは、引用そのものの後に別の候補として並べる。
 * 閉じていないフェンスは、応答の終わりまでをコードとみなす。
 */
export function extractParts(markdown: string): Part[] {
	const lines = markdown.split("\n");
	const parts: Part[] = [];
	let i = 0;
	while (i < lines.length) {
		const open = FENCE.exec(lines[i]);
		// ``` の後の info string に ` は入らない (CommonMark)。
		if (open && !(open[2][0] === "`" && open[3].includes("`"))) {
			const [, indent, fence, info] = open;
			const body: string[] = [];
			i++;
			while (i < lines.length && !isClosing(lines[i], fence)) {
				body.push(stripIndent(lines[i], indent.length));
				i++;
			}
			i++; // 閉じのフェンス
			parts.push({ kind: "code", lang: info.trim().split(/\s+/)[0] ?? "", text: body.join("\n") });
			continue;
		}
		if (QUOTE.test(lines[i])) {
			const body: string[] = [];
			while (i < lines.length && QUOTE.test(lines[i])) {
				body.push(lines[i].replace(/^\s{0,3}> ?/, ""));
				i++;
			}
			const text = body.join("\n");
			parts.push({ kind: "quote", text });
			parts.push(...extractParts(text).filter((p) => p.kind === "code"));
			continue;
		}
		i++;
	}
	return parts;
}

function isClosing(line: string, fence: string): boolean {
	const trimmed = line.trim();
	if (trimmed.length < fence.length) return false;
	return [...trimmed].every((c) => c === fence[0]);
}

/** 開きのフェンスの字下げ (リストの中など) の分だけ、行頭の空白を落とす。 */
function stripIndent(line: string, width: number): string {
	let n = 0;
	while (n < width && n < line.length && line[n] === " ") n++;
	return line.slice(n);
}

/** 選択肢に出す 1 行の説明。 */
export function describe(part: Part, width = 60): string {
	const lines = part.text.split("\n");
	const first = (lines.find((l) => l.trim() !== "") ?? "").trim();
	const head = first.length > width ? `${first.slice(0, width - 1)}…` : first;
	const label = part.kind === "code" ? `コード${part.lang ? ` (${part.lang})` : ""}` : "引用";
	return `${label}: ${head} [${lines.length} 行]`;
}
