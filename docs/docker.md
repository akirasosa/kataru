# Run kataru with Docker

You need an x64 Linux machine, a ChatGPT or Google account whose plan includes Codex or Antigravity, and a [Gemini API key](https://aistudio.google.com/apikey). This setup sends no notifications to the phone and keeps no copies of the articles elsewhere.

1. Copy `deploy/docker/env.example` to `deploy/docker/.env` and fill it in.
2. Start the server. The first build takes a few minutes.

   ```sh
   docker compose -f deploy/docker/compose.yaml up -d --build
   ```

3. Install an agent and log in. `as-agent` keeps the server's keys away from it.

   ```sh
   docker compose -f deploy/docker/compose.yaml exec kataru as-agent bash
   ```

   For Codex:

   ```sh
   curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh
   codex login --device-auth
   ```

   For Antigravity, whose login has not been tested through a restart of the container:

   ```sh
   curl -fsSL https://antigravity.google/cli/install.sh | bash
   agy login
   ```

4. Restart the server, so that it finds the agent:

   ```sh
   docker compose -f deploy/docker/compose.yaml restart kataru
   ```

5. [Set up the app](clients.md) with `https://<KATARU_HOST>` and `KATARU_API_TOKEN`. With Codex, choose a model in the app's settings before you send a post, or set `KATARU_MODEL`: the default model is Antigravity's.

To see what the server does, run `docker compose -f deploy/docker/compose.yaml logs -f`.

## HTTPS

The app connects only over HTTPS. Set `KATARU_HOST` to a domain name that points at the machine, and the server gets a certificate from Let's Encrypt. Ports 80 and 443 must be reachable from the internet.

To use Tailscale or a proxy of your own instead, leave `KATARU_HOST` empty. The server then listens only on `127.0.0.1:8080` inside its container, so run the proxy in a container with `network_mode: service:kataru`. Turn off the proxy's admin API (`admin off` in Caddy): the agents can reach it, and could take the app's key through it.

## Security

The agents run as the user `agent`, which can read neither the keys nor the articles. Two gaps remain:

- An agent can read its own login.
- Agents can reach your local network and a cloud's metadata server (`169.254.169.254`). Block them outside the container if that matters.

Codex's own sandbox does not work inside a container, so it is off.
