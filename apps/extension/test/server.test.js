import { expect, it } from "bun:test";
import { originOf, problemWith, send } from "../src/server.js";

const settings = { origin: "https://wiki.example", key: "k" };
const post = "https://x.com/a/status/1";
const answering = (status, body) => async () => Response.json(body, { status });
const told = (fetch) => send(settings, post, fetch);
const unasked = () => expect.unreachable();
const offline = () => Promise.reject(new TypeError("Failed to fetch"));

it("sends only the post's part of the URL, with the key", async () => {
  const requests = [];
  await send(settings, `${post}/photo/1?s=20`, async (url, init) => {
    requests.push(new Request(url, init));
    return Response.json({}, { status: 201 });
  });

  expect(requests).toHaveLength(1);
  expect(requests[0].url).toBe("https://wiki.example/api/items");
  expect(requests[0].method).toBe("POST");
  expect(requests[0].headers.get("authorization")).toBe("Bearer k");
  expect(await requests[0].json()).toEqual({ text: post });
});

it("keeps the address of any other page from the server", async () => {
  const refusal = { ok: false, words: "X の投稿ではありません" };

  expect(await send(settings, "https://x.com/home", unasked)).toEqual(refusal);
  expect(await send(settings, `https://bank.example/?next=${post}`, unasked)).toEqual(refusal);
});

it("tells how the server answered", async () => {
  expect(await told(answering(201, {}))).toEqual({ ok: true, words: "kataru に追加しました" });
  expect(await told(answering(200, {}))).toEqual({ ok: true, words: "もう追加されています" });
  expect(await told(answering(401, { error: "unauthorized" }))).toEqual({ ok: false, words: "鍵が違います" });
  expect(await told(async () => new Response("<html>", { status: 502 }))).toEqual({
    ok: false,
    words: "サーバーに断られました（502）",
  });
  expect(await told(offline)).toEqual({ ok: false, words: "サーバーにつながりませんでした" });
});

it("finds settings that do not work", async () => {
  expect(await problemWith(settings, answering(200, { items: [] }))).toBeUndefined();
  expect(await problemWith(settings, answering(401, {}))).toBe("鍵が違います");
});

it("takes only an https address", () => {
  expect(originOf(" https://wiki.example/any ")).toBe("https://wiki.example");
  expect(originOf("http://wiki.example")).toBeUndefined();
  expect(originOf("wiki.example")).toBeUndefined();
});
