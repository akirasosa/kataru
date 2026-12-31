# kataru

Share a post from X on your Android phone, and get back an article that explains it and a recording to listen to. Each morning kataru also picks a few posts and pages you would likely send, and does the same with them.

It runs on a server of your own, for one person. Articles are in English, or in any other language you write in the app's settings. The app's own words are in Japanese on a phone set to Japanese, and in English on any other.

## How it works

1. The app sends what you shared to the server.
2. The server has a coding agent, Codex CLI (`codex`) or Antigravity CLI (`agy`), write the article and a script for the recording as [agent/AGENTS.md](agent/AGENTS.md) says. Both run on a subscription.
3. The server turns the script into speech, with an OpenAI-compatible API or Google Cloud Text-to-Speech. On Google Cloud it also notifies the phone.

Articles and recordings are deleted after 90 days.

The agents read pages from anywhere, so they run as a user that can read neither the server's keys nor its data. They can still read their own login, and a malicious page might get them to leak it.

## Run it

- [With Docker](docs/docker.md), on any x64 Linux machine. Start here.
- [On Google Cloud](docs/google-cloud.md), as the author does: a free-tier VM, notifications on the phone, copies of the articles in Cloud Storage, and deploys from `main`.

Then [set up the app](docs/clients.md), and if you like the browser extension and the search for your own agents.

## Settings

Choose the model and the language in the app. The rest are environment variables: in `deploy/docker/.env` with Docker, or on the VM with `sudo systemctl edit kataru`. Any user of the VM can read what is set there, the agents included, so give `SPEAK_KEY` in a file that only root can read, named by `EnvironmentFile=`.

| Name | Default | |
| --- | --- | --- |
| `KATARU_MODEL` | `gemini-4-hydrogen-high` | The model until you choose one in the app. Codex models are `codex/<model>/<effort>` |
| `KATARU_TIME_LIMIT` | `20m` | The longest an article may take |
| `KATARU_READER` | `読者` ("the reader") | What the agent calls you |
| `KATARU_LANGUAGE` | `English` | The language of the articles until you choose one in the app, in your own words, such as `Brazilian Portuguese` |
| `KATARU_UTC_OFFSET` | `+9` | Your time zone. It does not follow daylight saving time |
| `SPEAK_URL`, `SPEAK_KEY`, `SPEAK_MODEL` | none, none, `tts-1` | An OpenAI-compatible API to speak with in place of Google |
| `SPEAK_VOICE`, `SPEAK_RATE` | `Puck`, `1.23` | Voice and speed; with `SPEAK_URL`, `alloy` and `1`. Google's [Chirp 3: HD](https://cloud.google.com/text-to-speech/docs/chirp3-hd) voices speak some 50 languages, and an article in another has no recording |
| `KATARU_PICK_HOUR` | `6` | The hour of the morning pick |
| `KATARU_PICK_SIMILAR`, `KATARU_PICK_SURPRISE` | `3`, `1` | How many picks are like what you send, and how many are not |
| `KATARU_EXAMPLES` | none | A file of posts you like, for picks before you have sent many: `[{"url": "…", "author": "…", "text": "…"}]`. With Docker, mount it into the container |
| `KATARU_BUCKET` | `<project ID>-kataru` | Google Cloud only: the bucket for copies of the articles |

## Development

The server and the Android app are written in [Blood](https://github.com/anomalyco/blood).

| Folder | |
| --- | --- |
| `blood/` | The server and the Android app |
| `apps/extension/` | The browser extension, for Chromium |
| `agent/` | What the agents are told |
| `deploy/`, `cloudbuild/`, `infra/` | Docker, and the author's setup on Google Cloud |

```sh
mise install
mise run check            # types, lint and tests
mise run build-blood-app  # the app's APK
```

Read [AGENTS.md](AGENTS.md) and [blood/AGENTS.md](blood/AGENTS.md) before you change something.

## License

[MIT](LICENSE). The icons in `blood/android/res/drawable` are from Google's [Material Icons](https://github.com/google/material-design-icons), under the Apache License 2.0.
