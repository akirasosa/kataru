# The app and other clients

## Android app

There is no APK to download: build one with your own key. You need [mise](https://mise.jdx.dev), and on Linux also `clang`, `lld`, `curl`, `git`, `unzip` and `zip`. Run:

```sh
mise install
mise exec -- android --no-metrics sdk install build-tools/37.0.0 platforms/android-37.0 ndk/27.1.12297006
mise run build-blood-app
```

Copy `build/kataru-blood.apk` to the phone and open it there.

The app asks for the server's address and `KATARU_API_TOKEN` when it first opens.

If you set `KATARU_URL` and `KATARU_API_TOKEN` for the build, they go into the APK. Do not give such an APK to anyone.

## Browser extension

For Chromium browsers. On the extensions page, turn on developer mode, choose "Load unpacked" and select `apps/extension/src`. Enter the server's address and `KATARU_API_TOKEN` in the settings that open.

On X, send a post with the book button beside its share button. Alt+X (Option+X on a Mac) sends the post whose page is open. On other sites, right-click a link to a post.

## Search from your own agents

The server lets agents search and read the articles over MCP, at `/mcp`, with `KATARU_SEARCH_TOKEN`. For Antigravity, add this to `~/.gemini/config/mcp_config.json`:

```json
{
  "mcpServers": {
    "kataru": {
      "serverUrl": "<server>/mcp",
      "headers": { "Authorization": "Bearer <KATARU_SEARCH_TOKEN>" }
    }
  }
}
```

To skip the confirmation each time, add `mcp(kataru/*)` to `permissions.allow` in `~/.gemini/antigravity-cli/settings.json`.

Do not give this key to the agents that write the articles. They read pages from anywhere.
