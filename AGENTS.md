# Repository topology and publishing

- The topmost upstream is `shwchurch2023/t5`. Start from its current default branch and publish changes to that repository first. Treat the local remote name `origin` as a label and verify its URL before pushing.
- Publish upstream from macOS using a GitHub identity with write access to `shwchurch2023/t5`. Transfer reviewed commits from the Linux publisher to the Mac with patches or cherry-picks. Keep the account-wide private key on the Mac and use GitHub’s required pull-request workflow for protected branches.
- After the upstream change is accepted, verify the new upstream commit on GitHub and sync it to confirmed downstream forks that are in scope. Start from each fork’s current default branch, preserve its local changes, and use a normal push with credentials authorized for that fork. Record each resulting commit or access blocker.
- `shwchurch3/t5` is the former upstream. Treat it as a legacy repository outside routine sync. The Pages and media repositories have their own publication destinations. Verify the fork relationship on GitHub before adding any repository as a downstream. Leave `lanshunfang/t5` out of routine syncs unless the user explicitly includes it.
- An explicit user request can override this topology or the sync scope for the task at hand. Preserve branch history and follow the destination repository’s protections.
