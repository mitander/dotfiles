import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";

// Run the Markdown scripts in template order against the pinned browser bundles.
const page = readFileSync(0, "utf8");
const body = {
  textContent: page
    .match(/<div class="markdown-body">([\s\S]*?)<\/div>/)[1]
    .replaceAll("&gt;", ">"),
};
const context = {
  document: { querySelector: () => body },
  hljs: { highlightAll() {} },
};
context.window = context;
for (const [, src] of page.matchAll(/<script defer src=['"]([^'"]+)['"]/g)) {
  if (src === "/live-preview.nvim/static/ws-client.js") break;
  if (src.startsWith("/live-preview.nvim/static/markdown/")) {
    runInNewContext(
      readFileSync(process.argv[2] + src.slice("/live-preview.nvim".length), "utf8"),
      context,
      { filename: src },
    );
  } else if (src.startsWith("data:text/javascript;base64,")) {
    runInNewContext(Buffer.from(src.split(",")[1], "base64").toString(), context);
  }
}
assert.match(body.innerHTML, /markdown-alert-warning/);
assert.match(body.innerHTML, /<strong>Unstable<\/strong> API/);
assert.doesNotMatch(body.innerHTML, /\[!WARNING\]/);

function update(text) {
  context.text = text;
  runInNewContext("livepreview_render(text)", context);
  return body.innerHTML;
}
for (const title of ["Note", "Tip", "Important", "Warning", "Caution"]) {
  const html = update(
    `> [!${title.toUpperCase()}]\n>\n> Read [this](guide.md).\n>\n> - One\n> - Two`,
  );
  assert.ok(html.includes(`markdown-alert-${title.toLowerCase()}`));
  assert.ok(html.includes(`</svg>${title}</p>`));
  assert.match(html, /<a href="guide.md">this<\/a>/);
  assert.match(html, /<\/ul>\s*<\/div>/);
  assert.doesNotMatch(html, /<p[^>]*><\/p>/);
}
const literal = update(
  "> [!WARNING] inline\n\n> [!OTHER]\n\n> > [!TIP]\n\n```md\n> [!NOTE]\n- [x] example\n```",
);
assert.doesNotMatch(literal, /markdown-alert|checkbox/);
assert.match(literal, /<blockquote>/);
assert.match(literal, /\[!NOTE\]/);
const tasks = update("- [x] **done**\n- [ ] https://example.com\n- ordinary");
assert.equal(tasks.match(/type="checkbox" disabled/g).length, 2);
assert.equal(tasks.match(/disabled checked/g).length, 1);
assert.match(tasks, /data-source-line="0"/);
assert.match(tasks, /<strong>done<\/strong>/);
assert.match(tasks, /<a href="https:\/\/example.com">/);
