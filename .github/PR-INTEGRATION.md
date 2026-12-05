# PR integration: AMCHECK opens a PR to the site

The `open PR` job in `_amcheck-core.yml` opens one pull request per run against
`Portable-Linux-Apps/Portable-Linux-Apps.github.io`. The PR changes only the `# SIZE:` and
`# REQUIRES:` lines of the apps measured in that run. The job is off unless the run is
dispatched with `open_pr` set to true.

The GitHub App `pla-integration` (owner `kazam0180`, id 6009186 at the time of writing;
permissions `contents: write`, `pull_requests: write`) mints a token for the job.

## 1. Install the app on the site repository

1. Open https://github.com/apps/pla-integration and click **Install** (or **Configure** if it is
   already installed).
2. Choose the account **Portable-Linux-Apps**. You need owner rights there. If the org requires
   approval for apps, an owner must approve the request.
3. Select **Only select repositories** and choose `Portable-Linux-Apps.github.io`.
4. Confirm. The installation page shows the repository under the org.

The token is minted for the owner `Portable-Linux-Apps` and the repository
`Portable-Linux-Apps.github.io`. The app must be installed there, or the mint step fails.

## 2. Get the App ID and a private key

1. App settings (https://github.com/settings/apps/pla-integration): copy the **App ID** (a number).
2. Same page, **Private keys** → **Generate a private key**. A `.pem` file downloads once.
   Store it outside the repository, and delete it after the secret is set.

## 3. Set the secrets where the workflow runs

The sweep runs in `Nemo-010/amcheck-measure` (the test copy). Set the secrets there:

```sh
gh secret set PLA_APP_ID --repo Nemo-010/amcheck-measure --body '<app id>'
gh secret set PLA_APP_KEY --repo Nemo-010/amcheck-measure < /path/to/pla-integration.pem
rm /path/to/pla-integration.pem
```

`PLA_APP_KEY` is the whole PEM file, including the `BEGIN` and `END` lines. The workflow
passes secrets through with `secrets: inherit`, so no other wiring is needed.

Check the names only, never the values: `gh secret list --repo Nemo-010/amcheck-measure`.

## 4. How the job works

1. **App token:** `actions/create-github-app-token@v1` with `app-id` and `private-key` from the
   secrets, `owner: Portable-Linux-Apps`, `repositories: Portable-Linux-Apps.github.io`.
2. **Checkout:** the site's `main` (not the pinned commit used by the archive), with the token.
3. **Write:** `write-back.sh` writes the SIZE and REQUIRES lines of this run's apps into the
   fresh checkout. It validates each file with the site tool, as the archive job does.
4. **Branch and commit:** only when a file changed. Branch
   `amcheck/size-requirements-<run number>-<attempt>` (unique per run, so reruns never collide).
   The commit is authored as Nemo, the identity set by the house rules.
5. **PR:** `gh pr create` with the app token. The body starts with the salute and ends with the
   standard lines. Its author should be `pla-integration[bot]`; the first real PR confirms it.

If no field changed, the job writes "no field changed on main: no PR" to the summary and stops.

## 5. First test (one app, one PR)

Dispatch AMCHECK with `what_test` set to one app that has no fields on the site yet, for example
`zk`, `measure` set to `always`, and `open_pr` set to true. Expect exactly one PR, changing only
that app's file. Read the job "open PR" in the run log before you dispatch anything bigger.

## 6. Known limits

- One PR per run. A full sweep opens up to about 21 PRs, one for each 500-app run. Decide before
  the sweep whether to enable `open_pr` for it.
- The site may merge other changes to the same app file. The PR is built on the current `main`,
  so a conflict is possible only on the SIZE or REQUIRES line itself.
- If the app is suspended, uninstalled from the repository, or its key is rotated, the mint step
  fails. The job then stops before any push. Fix the secret or the installation and rerun.
- `open_pr` is opt-in. Nothing is pushed to the site while it is false.
