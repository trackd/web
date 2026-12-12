# Release x64.se from trackd/web

The production configuration is `https://x64.se` with base path `/`. The initial
source, checked-in documentation, recording plans, locked input downloads and
frozen recorder belong in https://github.com/trackd/web. Generated `dist/`, local
input downloads, caches and node_modules are ignored.

## Repository setup

1. Push the reviewed site source to the `main` branch of `trackd/web`.
2. In Settings > Pages, choose **GitHub Actions** as the publishing source.
3. Set the Pages custom domain to **x64.se**. For Actions deployments, GitHub
   configures this in repository settings; a CNAME file is not required.
4. Review the `github-pages` environment and restrict deployments to main.
5. Run **Documentation** with `publish: false` to verify the hosted build.
6. Run **Refresh documentation recordings** on main with `module: all`, blank
   bundle fields, and `publish: false` to verify a full hosted Windows capture.
   After validation, its separate persistence job commits generated documentation
   and recordings to main. Review that commit and its downloadable evidence.
   Recording jobs use a read-only token; only persistence has `contents: write`.
   Ensure repository rules permit this generated documentation commit. Publishing
   remains a separate explicit choice.

## Domain

Verify ownership in GitHub account Settings > Pages and add the TXT record GitHub
provides. Configure the repository custom domain before changing DNS.

For the apex `x64.se`, use an ALIAS/ANAME to `trackd.github.io` if supported, or
these four A records at `@`:

| Type | Name | Value |
| --- | --- | --- |
| A | @ | 185.199.108.153 |
| A | @ | 185.199.109.153 |
| A | @ | 185.199.110.153 |
| A | @ | 185.199.111.153 |
| CNAME | www | trackd.github.io |

The `www` record is optional and allows GitHub's canonical-domain redirect.
Wait for the DNS check and certificate, then enable **Enforce HTTPS**.
These are preparation instructions; repository Pages settings and DNS have not
been changed by the local build.

Source: https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site

## Deploy and verify

Run **Documentation** from main with `publish: true` after reviewing the hosted
checks. It uploads the tested `dist/` artifact and deploys through GitHub Pages.
A recording-refresh manual run can also deploy its newly generated site with
`publish: true`; archive/commit its generated snapshots separately to preserve
that exact published content for the next static deployment.

Verify the homepage, blog/feed.xml, sitemap.xml, a plain recording, a graphics
recording and a versioned command link at https://x64.se/. Check that canonical,
Open Graph, feed and sitemap URLs all use x64.se and no `/testdummy` prefix.

For rollback, revert the source/snapshot change on main and run Documentation
again with `publish: true`. DNS does not need to change.

## Local evidence

Launch coverage is nine Gallery modules, 82 dedicated command playbooks and 116
recordings. Two TerminalSessions examples are guarded rather than executing the
operation; the deferred Azure demo and older extra SystemMonitor demo are
labeled seeded previews. See README for the data and recording contracts.
Hosted checks and domain activation must be verified separately from local
checks; neither is implied by a successful local build.

