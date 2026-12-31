// Puts a button beside the share button of every post on X. X names its parts differently from one version of the page
// to the next, and in every language, so this goes by roles and links alone.

const SVG = "http://www.w3.org/2000/svg";
const MARK = "data-kataru";

/**
 * The post a row of buttons belongs to. A quoted post sits inside the same article: it is an article of its own, or
 * its link has no words. The post's own link holds its date.
 */
const postOf = (bar) => {
  const article = bar.closest("article");
  const links = [...(article?.querySelectorAll('a[href*="/status/"]') ?? [])];
  return links.find(
    (link) => /\/status\/\d+$/.test(link.href) && link.textContent.trim() !== "" && link.closest("article") === article,
  )?.href;
};

/** An open book, in lines like X's own icons. */
const icon = () => {
  const svg = document.createElementNS(SVG, "svg");
  const path = document.createElementNS(SVG, "path");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.style.cssText = "width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2;stroke-linejoin:round";
  path.setAttribute("d", "M12 6.5C10 5 7 4.5 3 4.5v14c4 0 7 .5 9 2 2-1.5 5-2 9-2v-14c-4 0-7 .5-9 2zm0 0v14");
  svg.append(path);
  return svg;
};

/** Fails when the extension was updated after the page was opened, sometimes by throwing: async makes both one. */
const ask = async (url) => chrome.runtime.sendMessage({ url });

const sendButton = (bar) => {
  const button = document.createElement("button");
  button.type = "button";
  button.title = "kataru に送る";
  button.setAttribute("aria-label", button.title);
  button.setAttribute(MARK, "");
  button.style.cssText =
    "all:unset;box-sizing:border-box;flex:none;display:flex;align-items:center;justify-content:center;" +
    "width:36px;height:36px;cursor:pointer";
  button.style.color = getComputedStyle(bar.querySelector("button")).color;
  button.append(icon());
  let sending = false;
  button.addEventListener("click", async (event) => {
    // A click anywhere else in the post opens it.
    event.stopPropagation();
    event.preventDefault();
    // Only the user's own click sends: the page's scripts can click too.
    if (!event.isTrusted || sending) return;
    sending = true;
    button.style.opacity = "0.4";
    await ask(postOf(bar)).catch(() => {
      button.style.width = "auto";
      button.textContent = "ページを再読み込みしてください";
    });
    button.style.opacity = "";
    sending = false;
  });
  return button;
};

const addButtons = () => {
  for (const bar of document.querySelectorAll(`article [role="group"]:not(:has([${MARK}]))`)) {
    // A video's controls are a group too, but open no menu.
    if (bar.querySelector('button[aria-haspopup="menu"]') && postOf(bar) !== undefined) bar.append(sendButton(bar));
  }
};

new MutationObserver(addButtons).observe(document.documentElement, { childList: true, subtree: true });
addButtons();
