import { send } from "./server.js";

// Scripts put into pages could read the key otherwise.
chrome.storage.local.setAccessLevel({ accessLevel: "TRUSTED_CONTEXTS" });

/** Runs inside the page, so it can use nothing from this file. */
const showToast = (words) => {
  const id = "kataru-toast";
  document.getElementById(id)?.remove();
  const toast = document.createElement("div");
  toast.id = id;
  toast.setAttribute("role", "status");
  toast.textContent = words;
  toast.style.cssText =
    "all:initial;position:fixed;top:24px;left:50%;transform:translateX(-50%);z-index:2147483647;padding:12px 20px;" +
    "border-radius:8px;background:#222;color:#fff;font:14px/1.5 system-ui;box-shadow:0 2px 12px #0006";
  document.documentElement.append(toast);
  setTimeout(() => toast.remove(), 4000);
};

/** On a page that takes no script, such as the browser's own, the button's badge tells instead. */
const tell = ({ ok, words }, tabId) =>
  chrome.scripting
    .executeScript({ target: { tabId }, func: showToast, args: [words] })
    .catch(() => chrome.action.setBadgeText({ tabId, text: ok ? "✓" : "!" }));

const sendFrom = async (tab, url) => {
  const { settings } = await chrome.storage.local.get("settings");
  if (settings === undefined) return chrome.runtime.openOptionsPage();
  return tell(await send(settings, url), tab.id);
};

chrome.action.onClicked.addListener((tab) => sendFrom(tab, tab.url));

chrome.contextMenus.onClicked.addListener((info, tab) => sendFrom(tab, info.linkUrl));

// From the buttons that timeline.js puts on X.
chrome.runtime.onMessage.addListener(({ url }, { tab }, done) => {
  sendFrom(tab, url).finally(done);
  // Keeps the channel open until then.
  return true;
});

chrome.runtime.onInstalled.addListener(({ reason }) => {
  chrome.contextMenus.create({
    id: "send",
    title: "kataru に送る",
    contexts: ["link"],
    targetUrlPatterns: ["x.com", "twitter.com"].map((host) => `*://*.${host}/*/status/*`),
  });
  if (reason === "install") chrome.runtime.openOptionsPage();
});
