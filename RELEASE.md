# Publish x64.se

GitHub Pages must use **GitHub Actions** as its source, custom domain **x64.se**,
and **Enforce HTTPS** after GitHub issues the certificate. The production URL
and base path in `site.json` are `https://x64.se` and `/`.

## Release

1. Prepare and test changes on a staging branch. Run **Record module** with an
   optional exact `version`; the site validates the Gallery package and updates
   its version/hash lock and Gallery evidence. No per-command inventory changes
   are needed for modules using help discovery.
2. Run **Record module** for that module, or send the dispatcher a `module-release`
   event with its module name. Enter `command` only for a targeted recording fix.
3. Review the staging run's retained evidence. Staging runs neither persist nor
   deploy. Their `dist/` artifact is a preview build, not a hosted preview URL.
4. Merge reviewed workflow changes. A successful **Record module** run on main
   saves the validated package and automatically triggers **Documentation** to
   rebuild, test and deploy through the `github-pages` environment. A manual
   **Documentation** run with `publish: true` remains available.
5. Verify the homepage, blog feed, sitemap, a plain recording, a SIXEL recording
   and a versioned command link at https://x64.se/.

```powershell
gh workflow run record-module.yml --repo trackd/web --ref main -f module=fullscreen
gh workflow run site.yml --repo trackd/web --ref main -f publish=true
```

Main recording success publishes automatically; use a staging branch to review
changes before allowing that production path.
`https://trackd.github.io/web/` redirects to the custom domain; the bare
`trackd.github.io` URL is not this repository's site.

## Rollback

Revert the affected source or generated package commit on main, then run
**Documentation** with `publish: true`. DNS does not need to change.
Runtime downloads, input caches, node_modules and `dist/` stay out of Git.
