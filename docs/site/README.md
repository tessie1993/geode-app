# beatrealms3d.pages.dev

This folder is the website as it is served at https://beatrealms3d.pages.dev
(Cloudflare Pages project `beatrealms3d`, production branch `main`, no Git
integration: deploys are direct uploads).

It was captured from the live site on 15 December 2026, because the live site
was newer than any source in the repository, and then changed in two ways:

- the `CONTACT_EMAIL` placeholder was replaced with the real contact address;
- `privacy-policy.html` was rewritten to describe the Pro purchase check
  (source text: `docs/store/privacy-policy-draft.md`).

Because it is a capture, files the pages do not link to (for example a
`_headers` or `_redirects` file, if one ever existed) are not here.

## Deploy

Preview first, then production:

```
npx wrangler pages deploy docs/site --project-name beatrealms3d --branch policy-preview
npx wrangler pages deploy docs/site --project-name beatrealms3d --branch main
```

A deploy replaces the whole site with this folder.
