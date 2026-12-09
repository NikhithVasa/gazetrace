# Built with the AWS Agent Toolkit: aws-amplify skill

The competition requires building with the **AWS Agent Toolkit** and its **AWS Amplify skill**. This is the record of how the skill was installed and used while building GazeTrace. Raw terminal output is in [`agent-toolkit-logs/`](agent-toolkit-logs/).

## 1. Install the AWS CLI v2 and add the skill (2026-12-09, Pacific time)

```text
$ aws --version
aws-cli/2.43.5 Python/3.14.10 Linux/6.18.67+ exe/x86_64.debian.13

$ aws agent-toolkit add-skill --skill-name aws-amplify
  Installed aws-amplify (v3) to Cursor — ~/.cursor/skills.
```

([add-skill.log](agent-toolkit-logs/add-skill.log), [environment.log](agent-toolkit-logs/environment.log): skill `aws-amplify`, metadata version 3, with its `references/` folder.)

## 2. How the skill shaped the build

The coding agent loaded `SKILL.md` and read the reference files it points to, one step at a time:

| Skill guidance | What it decided in GazeTrace |
|---|---|
| **Gen 3 or Gen 2: decide first.** No project files means Gen 3 with database and sign-in is the default | Gen 3: `amplify.jsonc`, `aws amplifygen3`, managed Postgres and sign-in. No Gen 2 `amplify/backend.ts`, never mixing CLIs |
| `backend-start.md`: *start locally:* `local init --type fullstack` | Ran `aws amplifygen3 local init --type fullstack --app gazetrace` in the Vite app. It wrote `amplify.jsonc`, `migrations/` and `.secrets/` (git-ignored) and installed `@aws-amplifygen3/backend-client-js`. See [local-init.log](agent-toolkit-logs/local-init.log) |
| **Backend rule 2:** schema changes are new files in `migrations/` | `aws amplifygen3 local migration create --description "create reading sessions"` ([migration-create.log](agent-toolkit-logs/migration-create.log)) |
| **Backend rule 4:** a table's migration also grants it, enables RLS and adds `(select auth.uid())` policies; never `USING (true)` | `reading_sessions` has `owner_id text default auth.uid()`, RLS on, and owner-only select/insert/delete policies, with grants to `authenticated` only |
| **Backend rule 5 / `backend-page-with-login.md` step 4:** inline `AMPLIFY_BACKEND_URL` and `AMPLIFY_BACKEND_PUBLISHABLE_KEY` with Vite `define`; nothing that bypasses RLS goes to the browser | `vite.config.ts` `define` block; `src/lib/backend.ts` creates one `createClient(url, key)` |
| `backend-sdk-auth.md`: use `auth.signIn.email`, `auth.signUp.email`, `auth.getSession` → `data.session.user`; Supabase-style calls are *not available* | `src/components/AuthModal.tsx`, `src/lib/storage.ts` |
| `core-routes.md`: for an SPA, set `"spa_fallback": "/index.html"`, never a `"/*"` route | Added to `amplify.jsonc` (React Router routes `/test`, `/demo`, `/results/:id`, `/history`) |
| `getting-started.md` framework table: Vite needs no adapter and outputs to `dist` | `deploy` block: `npm ci` / `npm run build` / `dist` |
| **Critical rule 2:** run `npm run build` locally before deploying | `npm run build` and `npm test` pass (see README) |
| **Critical rule 1:** verify credentials first with `aws amplifygen3 app list` | Ran it: no credentials on the build machine yet (`exit 253`, [credentials-check.log](agent-toolkit-logs/credentials-check.log)), so nothing was created in AWS. The owner signs in with `aws login` and deploys |
| **Critical rule 3:** wait for the owner's yes before `deploy -e production`; default to `preview` | README deploy steps: `deploy` (preview) first, production only after checking it |
| `backend-local-setup.md`: without Docker, finish what works (`local init` makes no Docker calls) and don't install a container runtime yourself | The build machine has no Docker, so the local stack wasn't started. Guest mode (no backend) keeps local development and the demo working |
| Pricing and `backend-environments.md`: Basic plan is $0; an unused backend pauses after 7 days; `backend resume` | Cost section and judging-window note in README and article |

## 3. Commands for the owner to finish deployment

```bash
aws login
aws amplifygen3 app list                  # credentials check
aws amplifygen3 app get --app gazetrace   # make sure the name isn't an existing app
aws amplifygen3 create --git .            # creates the app from amplify.jsonc, connects GitHub
aws amplifygen3 deploy                    # preview: builds, applies migrations, prints the URL
aws amplifygen3 deploy -e production      # after checking preview
```

## 4. Deployment record (2026-12-09, Pacific time)

```text
$ aws amplifygen3 create          # app 'gazetrace' in account us-west-2, Basic plan; IAM role created by the CLI
$ aws amplifygen3 deploy          # preview:    https://preview-n3ee--gazetrace.amplify.app  (1 migration applied)
$ aws amplifygen3 deploy -e production   # production: https://gazetrace.amplify.app  (1 migration applied)
```
Logs: [create.log](agent-toolkit-logs/create.log), [deploy-preview.log](agent-toolkit-logs/deploy-preview.log), [deploy-production.log](agent-toolkit-logs/deploy-production.log), [smoke-preview.log](agent-toolkit-logs/smoke-preview.log), [smoke-production.log](agent-toolkit-logs/smoke-production.log) (headless-browser sign-up, test, cloud save, history, sign-out/in: all pass).
GitHub auto-deploy still needs the Amplify Gen 3 GitHub App installed on NikhithVasa (browser step); until then deploys are `aws amplifygen3 deploy` from the CLI.

## 5. iPhone companion app on the same Amplify Gen 3 backend (2026-12-09, Pacific time)

The coding agent re-read the aws-amplify skill before adding the iOS client:

| Skill guidance | What it decided for the iPhone app |
|---|---|
| `SKILL.md`: a Swift app defaults to Gen 2, *"Gen 3 if asked, with a web frontend"* | The owner asked for Gen 3, and GazeTrace already has its web frontend, so the iOS app is a second client of the **same** Gen 3 backend. No Gen 2 resources and no second backend |
| `backend-auth-data-api.md`: call `<endpoint>/rest/<table>` with `apikey` plus the user's Bearer JWT; sign in at `/auth/sign-in/email`, mint the JWT at `/auth/token` from the session cookie, and cache it for less than 15 minutes; write the flow by hand only where the SDK can't be installed | `ios/GazeTrace/Services/BackendClient.swift` does exactly this with `URLSession` (cookie storage), caching the JWT for 10 minutes and dropping it on a 401 |
| Same doc: the backend trusts only its own origins (`trustedOrigins` for others) | The app sends `Origin: https://gazetrace.amplify.app`, the production site's own origin, so no new trusted origin was needed |
| Backend rule 5: only the publishable key goes to clients; nothing that bypasses RLS | The repo is public, so nothing is committed. The web build emits `/backend-config.json` (URL plus publishable key, both already in the public JS bundle), and the app fetches it at first launch |
| `backend-migrations-create.md`: schema changes are new migration files, written to run anywhere; never edit an applied one | `aws amplifygen3 local migration create --description "allow ios sources"` created `migrations/20261209092021_allow_ios_sources.sql`. A `DO` block drops the old `source` check by looking it up in the catalog, then adds one allowing `truedepth` and `touch` ([log](agent-toolkit-logs/migration-create-ios.log)) |
| Critical rule 3: deploy `preview` first, production after checking | `deploy` → preview, verified with [ios-api-check-preview.log](agent-toolkit-logs/ios-api-check-preview.log), then `deploy -e production` → [ios-api-check-production.log](agent-toolkit-logs/ios-api-check-production.log) |

```text
$ aws amplifygen3 deploy                 # preview: 1 migration applied (allow_ios_sources) — deploy-preview-ios.log
$ python3 scripts/ios-api-check.py https://preview-n3ee--gazetrace.amplify.app
  backend-config.json 200 · sign-up 200 · sign-in 200 · token 200 · insert truedepth 201 · bogus source 400
  list 200 · get 200 · anon 401 (no grant) · delete 204 · sign-out 200
$ aws amplifygen3 deploy -e production   # production: 1 migration applied — deploy-production-ios.log
$ python3 scripts/ios-api-check.py https://gazetrace.amplify.app   # same results, Origin = production site
```
`scripts/ios-api-check.py` replays the Swift client's HTTP calls with the same headers. `scripts/import-check.mjs` opens an iPhone JSON export in the deployed web History, and the report shows the TrueDepth extras ([screenshot](screenshots/14-web-opens-iphone-session.png)). Still on the free Basic plan: no Bedrock, no paid features, and no IAM access keys.
