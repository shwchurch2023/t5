# GitHub SSH key rotation

## Identify repositories and accounts

For t5 source, use `shwchurch2023/t5` as the topmost upstream. The former `shwchurch3/t5` repository falls outside routine sync. Publish upstream from macOS with an authorized account key and keep that account credential off Linux. Explicit user instructions can override the destination or sync scope.

- Map each actual `owner/repo`, remote URL, default branch, and required Git operations. Include the source upstream, confirmed forks, and the Pages or media repositories in scope. Verify the upstream and forks through GitHub’s repository metadata or an authorized signed-in browser. A local remote named `origin` does not establish the fork relationship.
- Identify the GitHub account with repository administration rights. For private repositories, a public API 404 or an SSH repository-not-found error can reflect missing access. Use the signed-in account for GitHub changes and test Git transport from the intended host.

## Generate and register replacements

1. For automation that needs repository access, generate a fresh Ed25519 key pair per repository on the trusted publisher. Use names that identify the repository and rotation, keep the directory private and private keys at mode `0600`, and share public keys and fingerprints only.
2. Register each public key once, in its repository’s **Settings → Deploy keys**. Grant write access only where the publisher must push. Audit account-wide credentials from **SSH and GPG keys**. [GitHub deploy keys](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/managing-deploy-keys#deploy-keys)
3. Verify each key with an isolated SSH configuration, an explicit identity, `IdentitiesOnly=yes`, and strict host-key verification. `ssh -T` proves key recognition. Use `git ls-remote --symref <verified-remote> HEAD` to prove repository access and identify the default branch. Test the required write path separately. Keep the macOS account key on macOS, with agent forwarding disabled.
4. Inspect `useSSHKey` in `bin/common-utils.sh` and `bin/backup-t5-to-multiple-origins.sh` before changing identity selection. The shared helper can kill SSH agents and change the checkout’s SSH settings. The legacy backup script runs pushes on invocation and can force-push. Test with an isolated identity before changing a production job.

## Cut over and revoke

- Publish the intended source change from macOS to `shwchurch2023/t5` first. Sync only confirmed, authorized forks after upstream accepts the change. Preserve their changes and branch protections and record the verified commits.
- Match an old key by fingerprint with `ssh-keygen -lf <old-public-key>`. Check account SSH keys and repository deploy keys. Revoke the exact key when authorized. Verify replacements before retiring a working key during a planned rotation. For confirmed compromise, coordinate immediate revocation and job recovery.
- Record repository-to-key labels, fingerprints, and verification results. Keep private keys and tokens out of logs and Git. Treat inaccessible repositories or unregistered keys as blockers.
