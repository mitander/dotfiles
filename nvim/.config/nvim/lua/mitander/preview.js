// Classic deferred entry point for live-preview.nvim. The WebSocket client calls
// the same renderer as the initial page, before running Mermaid.
const livepreview_render = (() => {
  const md = window.markdownit({ html: true, linkify: true });
  md.use(livepreview_injectLinenumbersPlugin);
  md.use(markdownitEmoji);
  md.use(markdownitKatex);

  const icons = {
    note: "M8 7v5m0-8v.5 M15 8a7 7 0 1 1-14 0 7 7 0 1 1 14 0",
    tip: "M6 12c0-3-3-3-3-6a5 5 0 1 1 10 0c0 3-3 3-3 6zM7 15h2",
    important: "M2 1h12v11H7l-4 3v-3H2zM8 4v3m0 2v.2",
    warning: "M8 1 15 14H1zM8 6v3m0 2v.2",
    caution: "M5 1h6l4 4v6l-4 4H5l-4-4V5zM8 4v5m0 2v.2",
  };

  md.renderer.rules.alert_title = (tokens, index) => {
    const kind = tokens[index].meta;
    const title = kind[0].toUpperCase() + kind.slice(1);
    return `<p class="markdown-alert-title"><svg aria-hidden="true" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" style="margin-right:8px"><path d="${icons[kind]}"/></svg>${title}</p>\n`;
  };

  // Match block structure before inline parsing so code examples stay literal
  // and the remaining content still gets normal Markdown and math processing.
  md.core.ruler.before("inline", "github-blocks", ({ tokens, Token }) => {
    let inAlert = false;
    for (let i = 0; i < tokens.length; i++) {
      const open = tokens[i];
      if (inAlert && open.type === "blockquote_close" && open.level === 0) {
        open.tag = "div";
        inAlert = false;
        continue;
      }
      const body = tokens[i + 2];
      if (tokens[i + 1]?.type !== "paragraph_open" || body?.type !== "inline") continue;

      if (open.type === "list_item_open") {
        const task = /^\[([ xX])\][ \t]+/.exec(body.content);
        if (!task) continue;
        open.attrJoin("class", "task-list-item");
        const checked = task[1] === " " ? "" : " checked";
        body.content =
          `<input class="task-list-item-checkbox" type="checkbox" disabled${checked}> ` +
          body.content.slice(task[0].length);
        continue;
      }

      if (open.type !== "blockquote_open" || open.level !== 0) continue;
      const marker = /^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\][ \t]*(?:\n|$)/i.exec(body.content);
      if (!marker) continue;
      const kind = marker[1].toLowerCase();
      inAlert = true;
      open.tag = "div";
      open.attrSet("class", `markdown-alert markdown-alert-${kind}`);
      const title = new Token("alert_title", "p", 0);
      title.meta = kind;
      body.content = body.content.slice(marker[0].length);
      tokens.splice(i + 1, body.content ? 0 : 3, title);
    }
  });

  return (text) => {
    document.querySelector(".markdown-body").innerHTML = md.render(text);
    hljs.highlightAll();
  };
})();

livepreview_render(document.querySelector(".markdown-body").textContent);
