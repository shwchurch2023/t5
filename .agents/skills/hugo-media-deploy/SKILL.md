---
name: hugo-media-deploy
description: Trace, diagnose, and deploy Shwchurch WordPress uploads across the year-based Hugo GitHub Pages repositories. Use for missing uploads, archive routing, broken media links, or calendar-year cutovers.
---

# Deploy Shwchurch Hugo media

The topmost t5 source upstream is `shwchurch2023/t5`. The active Linux publisher checkout is normally `/mnt/hugo/github/t5`. Confirm its commit and configuration before assessing what runs. The production checkout at `51152eb` used three archive partitions. The former source repository, `shwchurch3/t5`, still showed two at `179f103` and falls outside routine sync. Use the macOS upstream workflow for source changes and keep account-wide GitHub keys on the Mac. The Pages and media repositories are separate publication destinations.

## Upload destinations

Use the year in the upload path, even when the parent post has a different publication year. The active publisher’s ranges are inclusive.

| Upload years | Published GitHub repository |
|---|---|
| 2008–2015 | `shwchurch4/shwchurch4.github.io` |
| 2016–2022 | `shwchurch2023media/shwchurch2023media.github.io` |
| 2023 through the previous year | `shwchurch2024media/shwchurch2024media.github.io` |
| Current year | `shwchurch7/shwchurch7.github.io` |

Each destination stores year-partitioned media under `wp-content/uploads/YYYY/`. The December 2026 inventory confirmed the third archive held 1,013 paths for 2023, 1,025 for 2024, and 990 for 2025. The main Pages repository held 2026 and some non-year upload directories. Recheck the boundary after New Year before drawing conclusions from a missing directory.

## Trace and verify

1. Read `bin/common-utils.sh` for `uploadsGitUsername*`, the matching `githubSplitPart_*` boundaries, and `currYear`. Follow the inclusive `deploy-uploads.sh` calls in `bin/deploy.sh`. The archive range ends at `currYear - 1`.
2. Follow the exact path from WordPress uploads through the export and generated Pages checkout. Check whether the year was present in the export and whether its deployment step was enabled. An archive can legitimately contain files omitted by a later export.
3. Verify the destination repository and branch with GitHub metadata. After fetching the destination branch, use `git ls-tree -r --name-only FETCH_HEAD -- wp-content/uploads/YYYY` to inspect committed paths. A shallow fetch with `--filter=blob:none --no-recurse-submodules` avoids fetching media blobs. Distinguish local staging directories from the published tree.
4. Inspect the rendered HTML for an affected page and compare its media host and path with the archive. Check the generated `pathDistributionMapping.txt` for the year and consider `pathDistributionMappingManual.txt` when a URL differs. Check the actual asset URL on Pages and the deployment for the commit that contains it. A file can exist in Git while a stale link or a failed Pages deployment still makes it unavailable.

## Publish an authorized change

- Verify the exact archive or Pages checkout, destination remote, branch, credential scope, and involved year range before running the existing scripts. `deploy-uploads.sh` moves year directories out of the generated main checkout, rewrites links, and uses the shared batch-commit helper to push the archive. `deploy.sh` also pushes the main Pages checkout. Use read-only checks for investigation.
- Preserve already-published archive media when an export is partial. Review intended additions, replacements, and deletions per destination before pushing. Use ordinary pushes and respect branch protection.
- Verify the accepted Git commit and a successful Pages deployment for each affected repository. Test an asset from the relevant year and a rendered page that links to it. If a destination or credential is blocked, report the exact repository and failing step.
