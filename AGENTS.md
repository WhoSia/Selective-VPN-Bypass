# AGENTS.md — Selective-VPN-Bypass thin router

Public repo (MIT). Portable Windows companion for SoftEther VPN Client: a Go 1.22 entrypoint embeds
three PowerShell 5.1 sources (`src/Gui.ps1`, `src/Core.ps1`, `src/Worker.ps1`). Read this first,
then only the doc your task needs.

## Where things are
- User-facing behavior, status/recovery expectations, safety limits: `README.md`.
- Contribution rules: `CONTRIBUTING.md`. Cumulative observed/decided/failed record: `DEVELOPMENT_LEDGER.md`.
- Security boundary: `SECURITY_BOUNDARY_PLAN_2026-11-22.md`; audits/reviews: `AUDIT_*.md`, `MAINTAINER_ADVERSARIAL_REVIEW_2026-11-23.md`.
- Go: `main.go`, `embedded_worker.go`, `reparse_*.go` (+ `*_test.go`). PowerShell: `src/*.ps1`, `tests/test-core.ps1`, `tests/test-live-recovery.ps1`.
- CI: `.github/workflows/build-windows.yml`, `live-recovery.yml` — build and artifact upload only (no commits, tags or releases).

## Verify (Windows; the Go entrypoint is Windows-only by design)
```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\tests\test-core.ps1
go test ./...
go build -trimpath -ldflags='-H windowsgui -s -w' -o SelectiveVPNBypass_GUI.exe .
```
A Linux host cannot build the Go entrypoint (`syscall.NewLazyDLL`). Source or CI evidence does not
establish live Windows DPI, button, VPN or route-rollback results.

## Rules (do not break)
- Keep it small, portable, easy to inspect and privacy-conscious. Changes must not overwrite routes owned by other software (including Tailscale); network changes are explicit, reversible and ownership-checked.
- Never include real local/school/public IPs, private domains, credentials or personal exception lists in issues, screenshots, commits or logs (test IPs are `<REDACTED>`). The default exception list stays empty; never auto-import a previous user's settings.
- Maintainer commits: author = committer `WhoSia <71053804+WhoSia@users.noreply.github.com>`, no AI trailers. GitHub Actions never commits, tags or releases (releases are manual by WhoSia after testing); external contributors keep their own attribution.
- Never claim runtime outcomes from source-only evidence; record each item in `DEVELOPMENT_LEDGER.md` with a KST timestamp and an evidence level (OBSERVED / COMMITTED / BUILT-LOCAL / UNVERIFIED / BLOCKED / PROPOSED) — never invent a time.
- `main` direct, no force-push, never push `.github/workflows/*` without the workflows permission.

## Anti-Drift & Lean Context (H33)
- Pin at start (immutable across compactions): write 3–5 lines once — `GOAL` (exact user outcome), `KEEP/BAN` (hard constraints & exact IDs/terms), `VERIFY` (done criteria) — never paraphrase from summary memory; re-read the pinned block after any compaction/long gap.
- Log short, pointer-first: ≤1 line per step (`fact + ID/path/commit/hash + delta`); no prose recaps, pasted outputs, or stacked history (details live in Git/Drive/receipt).
- Read lean, preserve essence: load JSON/TOC/targeted diffs before full files; never trim hard constraints, exact numbers, or user prohibitions to save tokens.
