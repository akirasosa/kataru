/** Longer than the server takes, short enough that the user is still on the page. */
const LIMIT_MS = 15_000;

/** The origin of the address typed in the settings. Only https, because the key goes with every request. */
export const originOf = (address) => {
  const url = URL.parse(address.trim());
  return url?.protocol === "https:" ? url.origin : undefined;
};

/** Only the post's own part, because the server takes the rest of what it is sent for the user's note on the post. */
const postIn = (url) => /^https?:\/\/(?:www\.|mobile\.)?(?:x|twitter)\.com\/\w+\/status\/\d+/.exec(url)?.[0];

/** The status and the server's reason, or undefined when no answer came. */
const ask = async ({ origin, key }, init, fetch) => {
  const answer = await fetch(`${origin}/api/items`, {
    ...init,
    headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
    signal: AbortSignal.timeout(LIMIT_MS),
  }).catch(() => undefined);
  if (answer === undefined) return undefined;
  const body = await answer.json().catch(() => undefined);
  return { status: answer.status, reason: body?.error ?? answer.status };
};

const refused = (answer) => {
  if (answer === undefined) return "サーバーにつながりませんでした";
  if (answer.status === 401) return "鍵が違います";
  return `サーバーに断られました（${answer.reason}）`;
};

/** Sends the post at a URL, and gives the words to show. */
export const send = async (settings, url, fetch = globalThis.fetch) => {
  const post = postIn(url);
  if (post === undefined) return { ok: false, words: "X の投稿ではありません" };
  const answer = await ask(settings, { method: "POST", body: JSON.stringify({ text: post }) }, fetch);
  if (answer?.status === 201) return { ok: true, words: "kataru に追加しました" };
  if (answer?.status === 200) return { ok: true, words: "もう追加されています" };
  return { ok: false, words: refused(answer) };
};

/** Why the settings do not work, or undefined when they do. */
export const problemWith = async (settings, fetch = globalThis.fetch) => {
  const answer = await ask(settings, { method: "GET" }, fetch);
  return answer?.status === 200 ? undefined : refused(answer);
};
