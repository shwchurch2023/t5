---
name: hugo-publishing-migration
description: Migrate or restore the Shwchurch WordPress-to-Hugo GitHub Pages publisher. Use for EC2 volume, backup tag, mount, SSH key rotation, and cron cutovers or for diagnosing publishing failures after a host move.
---

# Hugo publishing migration

1. Inventory the source and destination before changing either. Map the EC2 account, Region, instance, EBS volume ID, filesystem UUID, mount point, and backup-policy tags for each disk. Capture the existing cron modes and timezone, publisher account, source and Pages branch heads, latest successful Pages run, and pending deployment state.
2. Prepare and verify the destination volumes and backup coverage using [Volumes and backups](references/volumes.md). Plan for the peak of a full publication, including the generated site and media checkouts. A successful restore of a small mount test alone does not prove sufficient capacity.
3. Recover the source, exporter, and publication checkouts. Use [Cron and publishing](references/publishing.md) to restore the installed jobs and run the checks as `hugo`. Keep one active publisher during cutover so two hosts cannot consume the same export state or race Git pushes.
4. Validate both sides of the pipeline. On the host, confirm the export and publish result, remaining free space, and pending state. On GitHub, check the workflow for the commit actually pushed, then check a page or asset from that revision on the live site. Record an incremental no-change run as a scheduler check, separately from proof that content can publish.
5. Record the verified volume and policy mapping, mount capacity, cron modes, commit and workflow URLs, and any rollback resources still retained. Keep backup tag removal, volume disposal, resize, and watcher changes within the authorized cutover scope.

Use `shwchurch2023/t5` as the topmost upstream for source changes. For GitHub credential rotation or an upstream and fork cutover, read [GitHub SSH key rotation](references/ssh-rotation.md).

For an incident, start with the last host run and the corresponding Pages commit. A green Pages run for an older commit can coexist with a failed sync on the server. Use the relevant reference to diagnose the first failed phase before retrying.
