import { originOf, problemWith } from "./server.js";

const form = document.querySelector("form");
const status = document.querySelector("[role=status]");
const { address, key } = form.elements;

const save = async () => {
  const origin = originOf(address.value);
  if (origin === undefined) return "https:// で始まるアドレスを入れてください";
  // Before anything else is awaited: the browser asks the user only while it still counts as their click.
  const allowed = await chrome.permissions.request({ origins: [`${origin}/*`] });
  if (!allowed) return "サーバーへの接続が許可されていません";
  const settings = { origin, key: key.value.trim() };
  const problem = await problemWith(settings);
  if (problem !== undefined) return problem;
  await chrome.storage.local.set({ settings });
  return "保存しました";
};

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  status.textContent = "確かめています…";
  status.textContent = await save();
});

const { settings } = await chrome.storage.local.get("settings");
if (settings !== undefined) {
  address.value = settings.origin;
  key.value = settings.key;
}
