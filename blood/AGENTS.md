# The server and the Android app

Both are written in Blood as far as possible. The rules for the whole repository are in [../AGENTS.md](../AGENTS.md).

- `workspace.blood` and `../.mise.toml` name the same version of Blood. Its versions are not compatible, so raise it in a pull request of its own.

## Folders

| Folder | |
| --- | --- |
| `server/` | The server |
| `app/`, `android/` | What the app does, and how it does that on Android |
| `contract/` | The shape of the API and of `item.json`, for both the server and the app |
| `store/` | The server's data, in SQLite |
| `clients/`, `outside/` | Requests to other services, and the layer that really connects them |
| `agents/` | Runs `agy` and `codex` |
| `front/` | Takes HTTPS, in place of Caddy |
| `openssl/` | Cryptography and TLS with the system's OpenSSL |
| `page/`, `text/` | An article's HTML; characters, times and links |
| `jni/`, `dex/` | Calls Android's API; writes `classes.dex` |

- `server` and `android` do not import each other. What both use goes in `contract`.
- `CREATE TABLE` in `store` has an effect only where there is no table yet. Servers already have theirs, so a change also needs code that alters it.
- Requests over HTTPS go through `clients.Web`. Do not use `http.Client.Live` or `http.fetch`: they use Blood's TLS, not OpenSSL.
- Add a new folder to `members` in `workspace.blood`, and limit what it may do with `caps` in its `package.blood`.

## HTTPS

- With `KATARU_HOST` set to its public name, the server also takes ports 443 and 80, and gets and renews a certificate from Let's Encrypt. Without it, something like Caddy has to stand in front.
- A user other than root needs `CAP_NET_BIND_SERVICE`.
- On a new machine, try with `KATARU_ACME=https://acme-staging-v02.api.letsencrypt.org/directory` first, then remove it. Let's Encrypt limits how often you can fail and how many certificates you get.
- The log says `no new certificate` when getting one failed, `the certificate could not be written` when saving it failed, and `nothing takes HTTPS` when the ports are taken. The phone is not told.

## Android app

- `mise run build-blood-app` makes `build/kataru-blood.apk`. `KATARU_URL` and `KATARU_API_TOKEN` build the server's address and key into it; without them the app asks when it first opens. Never give an APK with a key to anyone. Notifications need `KATARU_GOOGLE_SERVICES`, the path of a `google-services.json`.
- What the app does goes in `app`, with tests. `android` holds only how Android does it. Only `jni` touches raw addresses.
- No Kotlin, Java or Gradle. The exceptions are the Java that Test Lab requires in `android/test/`, and Firebase Messaging in `android/push/`, which cannot be written anew.
- A method that Android calls goes in `android/classes/classes.blood`, with `Java_kataru_<class>_<method>0` in `android`.
- Firebase Test Lab tries each pull request that changes the app on a real phone, as `kataru-phone-test` in the Checks. The free tier allows 14 runs a day. Test Lab ends on 2027-09-30.
- For an emulator on an Intel machine, use a `google_apis` image of Android 12. Blood does not support Android on x86_64.

## Style

Follow Blood's [docs/style.md](https://github.com/anomalyco/blood/blob/main/docs/style.md). Before you write, read `blood guide style`, `blood guide naming` and `blood guide traps`. Look up the standard library with `blood guide std` or `blood show <name>`. These are easy to get wrong, or are rules of this repository:

- Put `pub` or `priv` on every top-level declaration and every field of a `pub struct`; without either it is public. A `priv` method can be called only from its own file, so one that another file in the folder calls is `pub`.
- There is no formatter. Indent with 4 spaces.
- Read and write JSON with `@derive(std.Json)`. If you build it by hand, say why in a comment.
- Code with `Unsafe` or `ffi` goes in a small package of its own.
- An index out of range, an integer overflow or a failed `assert` cannot be caught: it ends the process, or becomes a Java exception in `android`. Check the range of a value from outside before you use it.
- Use `std.SecureMap` for a map whose keys are strings from outside.
- Tests go in `<file>_tests.blood`. Replace the outside world with layers for tests, such as `std.sys.MemFs` and `std.sys.Clock.Test`.
- After a change of style alone, check that the binary is the same to the byte. `blood build server.main -o <file>` makes the server's, and the `blood build` in `scripts/build-blood-app` the app's.
