# Run kataru on Google Cloud

The server fits a free-tier VM (e2-micro). Speech is free up to a million characters a month, then $30 per million. Cloud Build deploys what reaches `main` to the VM and the phone.

Copy the repository into a private one of your own first. Do not deploy from a public repository or a fork, which is public too: the Checks show the server's log and the project ID to anyone.

## Set up the server

1. Create a project and link it to billing. In the `default` network, delete `default-allow-ssh`, `default-allow-rdp` and `default-allow-icmp`: SSH goes only through IAP.
2. Create the VM and the rest. The first `apply` fails at the Cloud Build triggers until step 4 is done.

   ```sh
   cd infra
   export TF_VAR_project_id=<project ID>
   export TF_VAR_github_owner=<your account> TF_VAR_github_repository=<your private repository>
   gcloud storage buckets create "gs://$TF_VAR_project_id-tfstate" --location us-west1 --uniform-bucket-level-access
   terraform init -backend-config="bucket=$TF_VAR_project_id-tfstate"
   terraform apply
   ```

   `TF_VAR_name` names the VM (`kataru` by default). With another name, give `deploy/on-vm` `--vm <name>`. If you name the articles' bucket with `TF_VAR_articles_bucket`, set `KATARU_BUCKET` on the VM to the same name.

3. Put the values in Secret Manager. The server does not start while one is missing. A trailing newline breaks a key, so add them like this: `printf %s <value> | gcloud secrets versions add <name> --data-file=-`.

   | Name | Value |
   | --- | --- |
   | `KATARU_API_TOKEN` | The app's key, from `openssl rand -base64 32` |
   | `KATARU_SEARCH_TOKEN` | The key with which your own agents search the articles, made the same way |
   | `GEMINI_API_KEY` | A key from [AI Studio](https://aistudio.google.com/apikey) |
   | `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_AI_TOKEN` | For Workers AI, which scores search results. The token needs only `Workers AI - Read` |

4. [Connect your repository to Cloud Build](https://console.cloud.google.com/cloud-build/triggers;region=global/connect) and close the page without creating a trigger. If it does not open, run `gcloud services enable cloudbuild.googleapis.com` first.
5. Run `terraform apply` again, then run the [trigger](https://console.cloud.google.com/cloud-build/triggers;region=global) `kataru-server` once on `main`.

## Log the agents in

On the VM, as `sudo -iu kataru-agent`:

```sh
~/.local/bin/agy login

# For Codex as well
curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh
~/.local/bin/codex login --device-auth
```

After you install Codex, `sudo systemctl restart kataru` adds its models to the app. Do not copy `~/.codex/auth.json` from another machine: when one refreshes the token, the other may be logged out.

Run Antigravity's Remote Control as `kataru-agent` too. As `kataru` it could read the keys and the articles.

```sh
export XDG_RUNTIME_DIR=/run/user/$(id -u)
~/.local/bin/agy remote-control start --name <name>
```

## Set up the app

Make the signing key once. If you lose it, the app cannot be updated without installing it anew.

```sh
(
  set -euo pipefail
  project=<project ID>
  work=$(mktemp -d)
  trap 'rm -r "$work"' EXIT
  openssl rand -hex 32 | tr -d '\n' >"$work/password"
  keytool -genkeypair -keystore "$work/key.p12" -storetype PKCS12 -storepass:file "$work/password" \
    -alias kataru-blood -dname "CN=kataru" -keyalg RSA -keysize 4096 -validity 36500
  base64 <"$work/key.p12" | gcloud secrets versions add BLOOD_KEYSTORE --project "$project" --data-file=-
  gcloud secrets versions add BLOOD_KEYSTORE_PASSWORD --project "$project" --data-file="$work/password"
)
```

In [App Distribution](https://console.firebase.google.com/project/_/appdistribution), choose kataru and press "Get started". Create a group of testers with the alias `kataru` and add your phone's Google account. Accept the invitation it receives, then run the trigger `kataru-blood-app` once on `main`.

For the [browser extension and the search](clients.md), `terraform output api_url` prints the server's address.

## Deploy

A change in `main` is deployed when no article is being made. If the new version does not start, the old one comes back.

To try a commit without merging it:

```sh
gcloud builds triggers run kataru-server --project <project ID> --sha=<commit>
```

A commit older than the one that runs is built but not started, and the output says so.

To go back to the version before:

```sh
deploy/on-vm --project <project ID> 'sudo /opt/kataru/current/deploy/vm/admin rollback'
```

`infra/builds.tf` holds what the tags `vm-status-` and `vm-logs-` run. `terraform apply` puts a change of it into effect.

## HTTPS

Caddy takes HTTPS on a new VM. The server can do it instead. First try with a test certificate, which ends with Caddy back, then switch. Each takes the server offline for up to a minute, and a failure brings Caddy back.

```sh
deploy/on-vm --project <project ID> 'sudo /opt/kataru/current/deploy/vm/admin front-try'
deploy/on-vm --project <project ID> 'sudo /opt/kataru/current/deploy/vm/admin front-on'
```

`front-off` goes back to Caddy.

## Troubleshoot

The server's log, with what the app reports from the phone in lines of `app event`:

```sh
deploy/on-vm --project <project ID> 'sudo journalctl -u kataru --since -1h -o cat'
```

- An agent's output is in `/var/lib/kataru/kataru/<id>/agy.log` on the VM.
- Pushing a tag `vm-status-<anything>` or `vm-logs-<anything>` puts the VM's state or log in the commit's Checks.
- This shows what the morning pick would choose, and changes nothing. Add the `KATARU_PICK_*`, `KATARU_EXAMPLES` and `KATARU_UTC_OFFSET` you have set:

  ```sh
  sudo -u kataru -H env KATARU_GCP=true /opt/kataru/current/kataru pick
  ```

## Restore the data

The articles are in the bucket. Recordings, what you have listened to, shared links, unfinished articles and settings are lost.

1. On your computer, run `gcloud storage cp -r gs://<articles' bucket>/items .`. The VM has no permission to read the bucket.
2. Put the folder in `/home/kataru/.local/share/kataru/` on the VM, owned by `kataru`.
3. Run `sudo -iu kataru /opt/kataru/current/kataru restore-items`, then `sudo systemctl restart kataru`.

A deleted article can be restored from the bucket's older versions for 30 days.
