# Publish x64.se

GitHub Pages must use **GitHub Actions** as its source, custom domain **x64.se**,
and **Enforce HTTPS** after GitHub issues the certificate. The production URL
and base path in `site.json` are `https://x64.se` and `/`.

## Release

1. Update the selected module's reviewed Gallery version and SHA-256 in
   `recording-inputs.lock.json`, its plan, and `content/gallery-packages.json`.
2. Run **Record module** for that module, or send the dispatcher a `module-release`
   event with its module name. Enter `command` only for a targeted recording fix.
3. Review the run's retained evidence and generated documentation commit on main.
4. Run **Documentation** on main with `publish: true`. It rebuilds and tests the
   saved source, uploads `dist/` and deploys through the `github-pages` environment.
5. Verify the homepage, blog feed, sitemap, a plain recording, a SIXEL recording
   and a versioned command link at https://x64.se/.

```powershell
gh workflow run record-module.yml --repo trackd/web --ref main -f module=Fullscreen
gh workflow run site.yml --repo trackd/web --ref main -f publish=true
```

Wait for the recording run and review its commit before invoking deployment.
`https://trackd.github.io/web/` redirects to the custom domain; the bare
`trackd.github.io` URL is not this repository's site.

## Rollback

Revert the affected source or generated package commit on main, then run
**Documentation** with `publish: true`. DNS does not need to change.
Runtime downloads, input caches, node_modules and `dist/` stay out of Git.
