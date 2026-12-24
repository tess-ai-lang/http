# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Current state

This repository is at the initial scaffold stage. Tracked files are limited to `README.md` ("HTTP lib for Tess language"), `LICENSE` (MIT, tess-ai-lang), `.gitignore`, and `.claude/skills/`. There is no source code, no `tess.toml`, and no build/test script yet — so no build, lint, or test commands exist. Do not assume commands or APIs; update this file once tooling and code land.

## Layout the repo is prepared for

`.gitignore` anticipates a Tess-language library layout: build output in `compiler/target/` and `compiler-tess/build/`, packaging in `deploy/debain/packages` and `deploy/win64/packages`, compiled plugin libraries in `examples/*.tlb`, plus `dist/`, `output/`, `runtime/prebuilt/`, and `*.exe`. Note the directory is spelled `debain` in `.gitignore` — keep the spelling consistent if you rely on the ignore rule.

The sibling workspace repo `../net` (Tess.Net, the Tess language socket library) is the closest existing example of Tess library conventions: `tess.toml` L2 plugin manifest, `src/net/*.tess` sources, `deploy/build.ps1` packaging to `dist/*.tlb`, `tests/*.tess` run with `tessc test`, and `examples/` with its own `examples/tess.toml`. Treat it as reference only, not as this repo's contract.

## Tooling

- `.mcp.json` is gitignored and holds an auth token — never commit it. It configures the `eazy-rag` MCP server.
- `.claude/skills/eazy-rag-*` define knowledge-base workflow skills targeting EAZY.RAG project **Tess.Http** (project ID 17). `/eazy-rag-init` refreshes this repo's docs in that project; `eazy-rag-task-*` / `eazy-rag-memory` etc. drive the task workflow.
