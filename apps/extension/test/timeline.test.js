import { expect, it } from "bun:test";
import { JSDOM } from "jsdom";
import timeline from "../src/timeline.js" with { type: "text" };

const bar = '<div role="group"><button aria-haspopup="menu"></button></div>';
const video = '<div role="group"><button>Play</button></div>';

/** The post each button on a page sends, by the id of the article that holds it. */
const sentFrom = (html) => {
  const { window } = new JSDOM(html, { url: "https://x.com/home", runScripts: "outside-only" });
  // A content script exports nothing.
  const postOf = window.eval(`${timeline}\npostOf`);
  return [...window.document.querySelectorAll("[data-kataru]")].map((button) => [
    button.closest("article").id,
    postOf(button.parentElement),
  ]);
};

it("puts one button on each post, not on a video's controls or what has no link", () => {
  const html = `
    <article id="plain"><a href="/a/status/1">Oct 27</a>${video}${bar}</article>
    <article id="ad">${bar}</article>`;

  expect(sentFrom(html)).toEqual([["plain", "https://x.com/a/status/1"]]);
});

it("sends the post itself, not the one it quotes or its photo", () => {
  // As on a post's own page, where the date comes last.
  const html = `
    <article id="quoting">
      <a href="/q/status/9"></a>
      <article><a href="/q/status/9">Oct 1</a>${video}</article>
      <a href="/a/status/2/photo/1">photo</a>
      <a href="/a/status/2">9:37 AM</a>${bar}
    </article>`;

  expect(sentFrom(html)).toEqual([["quoting", "https://x.com/a/status/2"]]);
});
