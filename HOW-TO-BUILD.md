# Cytometry Wiki — build & publish

Quartz site for `fcm-panel-wiki/`. Published at
**https://cytometry-wiki.pages.dev** via Cloudflare Pages, which builds from
**https://github.com/OsandaC/cytometry-wiki** on every push to `main`.

## What is and is not published

`sync-and-build.ps1` copies **all** of `../fcm-panel-wiki/wiki/` into `content/`. The only
exclusions are the ones listed in `sync-exclude.txt`:

| Excluded | Why |
|---|---|
| `state.md` | Queue, decisions, watch items — operational, not for readers |
| `state-archive.md` | Same, cold storage |
| `log.md` | Full ingest history |
| `.obsidian/`, `.DS_Store` | Editor and OS cruft |

**Everything else under `wiki/` is public by default and nothing else gates it.** Do not lean on
the exclusion list — it names four things, not a category of content.

`raw/` is **never** a sync source. The source PDFs are copyrighted and stay local. The wiki repo
`fcm-panel-wiki/` deliberately **has no git remote** — that is what keeps the PDFs off GitHub, and
it must stay that way.

## Rebuild and publish

```powershell
.\sync-and-build.ps1
```

The script syncs, runs three pre-publish checks, builds, then **asks before pushing**. The checks:

1. **FAIL (aborts)** — `state.md`, `state-archive.md` or `log.md` reached `content/`.
2. **WARN** — a PDF is in `content/` and would be published.
3. **WARN** — text matching titled names or email addresses.

Warnings do not stop the build; read them.

## Preview locally before publishing

```powershell
npx quartz build --serve --port 1330
```

Then open http://localhost:1330.

## First-time setup

Node 22+ is required (`.npmrc` sets `engine-strict=true`, so an older Node fails the install):

```powershell
winget install OpenJS.NodeJS.LTS
npm install
```

## Cloudflare Pages settings

The Pages project builds from the GitHub repo. Settings:

| Field | Value |
|---|---|
| Repository | `OsandaC/cytometry-wiki` |
| Production branch | `main` |
| Framework preset | None |
| Build command | `npx quartz build` |
| Output directory | `public` |
| Environment variable | `NODE_VERSION` = `22.16.0` |

`public/` is gitignored — Cloudflare runs the build itself from source.

**If the Pages project is named anything other than `cytometry-wiki`**, update `baseUrl` in
`quartz.config.ts` to match the real `*.pages.dev` hostname. RSS, sitemap and Open Graph links are
generated from `baseUrl`; if it is wrong they point at a host that does not exist.
