// pi/extensions/copy-part/parts.ts の単体テスト。test/pi-copy-part.bats から node --test で走らせる。
// /copy-part がコピーする中身が、応答に見えているコードや引用そのものになることを守る。

import assert from "node:assert/strict";
import { test } from "node:test";
import { extractParts } from "../pi/extensions/copy-part/parts.ts";

test("code blocks are copied without fences, with their language", () => {
	const md = "説明\n\n```bash\ncd /tmp\nls\n```\n\n~~~\nplain\n~~~\n";
	assert.deepEqual(extractParts(md), [
		{ kind: "code", lang: "bash", text: "cd /tmp\nls" },
		{ kind: "code", lang: "", text: "plain" },
	]);
});

test("a fence inside a list loses the list indentation", () => {
	const md = "1. 手順\n   ```sh\n   make\n     indented\n   ```\n";
	assert.deepEqual(extractParts(md), [{ kind: "code", lang: "sh", text: "make\n  indented" }]);
});

test("a shorter fence inside a longer one does not close it", () => {
	const md = "````md\n```js\nx\n```\n````";
	assert.deepEqual(extractParts(md), [{ kind: "code", lang: "md", text: "```js\nx\n```" }]);
});

test("an unclosed fence runs to the end of the message", () => {
	assert.deepEqual(extractParts("```py\nprint(1)"), [{ kind: "code", lang: "py", text: "print(1)" }]);
});

test("consecutive quote lines become one quote without the markers", () => {
	const md = "前\n> 一行目\n>\n> 三行目\n後\n> 別の引用";
	assert.deepEqual(extractParts(md), [
		{ kind: "quote", text: "一行目\n\n三行目" },
		{ kind: "quote", text: "別の引用" },
	]);
});

test("> inside a code block is not a quote", () => {
	assert.deepEqual(extractParts("```\n> not quote\n```"), [{ kind: "code", lang: "", text: "> not quote" }]);
});

test("a code block inside a quote is offered after the quote", () => {
	const md = "> 例:\n> ```sh\n> ls\n> ```";
	assert.deepEqual(extractParts(md), [
		{ kind: "quote", text: "例:\n```sh\nls\n```" },
		{ kind: "code", lang: "sh", text: "ls" },
	]);
});
