#!/usr/bin/env python3
"""One-command DX & CI harness synchronizer from consumer-app-factory to sibling app repos.

Keeps shared developer-experience & CI files consistent across all apps in the workspace
without manual copy-pasting. Automatically respects MintStax's custom TCG harness by
syncing only MintStax-safe shared tools there while syncing full DX/CI files to standard
factory apps (e.g. Stokko, bitecanvas).

Usage:
  python3 tool/sync_all_repos.py --dry-run
  python3 tool/sync_all_repos.py --verify
  python3 tool/sync_all_repos.py --repos Stokko,bitecanvas --verify
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import stat
import subprocess
import sys
from pathlib import Path

FACTORY_ROOT = Path(__file__).resolve().parent.parent

# (source_relative_to_factory, destination_relative_to_target_repo)
STANDARD_APP_SYNC_MAP: list[tuple[str, str]] = [
    ("tool/analyze_daemon.py", "tool/analyze_daemon.py"),
    ("tool/antigravity_warmup.sh", "tool/antigravity_warmup.sh"),
    ("tool/compare_ui_audit.py", "tool/compare_ui_audit.py"),
    ("tool/run_bundled_tests.py", "tool/run_bundled_tests.py"),
    ("tool/setup_self_hosted_turbo_runner.sh", "tool/setup_self_hosted_turbo_runner.sh"),
    ("tool/fast_check.sh", "tool/fast_check.sh"),
    ("templates/github_workflows/ci.yml", ".github/workflows/ci.yml"),
    ("templates/github_workflows/ui-audit.yml", ".github/workflows/ui-audit.yml"),
]

# MintStax has bespoke TCG/L10n workflows & scripts; sync only universally safe DX utilities.
MINTSTAX_SAFE_SYNC_MAP: list[tuple[str, str]] = [
    ("tool/antigravity_warmup.sh", "tool/antigravity_warmup.sh"),
    ("tool/setup_self_hosted_turbo_runner.sh", "tool/setup_self_hosted_turbo_runner.sh"),
]

# Consolidated UX Framework v2.0 SSoT files safe for ALL repos (including MintStax).
UX_CORE_SYNC_MAP: list[tuple[str, str]] = [
    ("docs/ux/01_principles.md", "docs/ux/01_principles.md"),
    ("docs/ux/02_design_spec_and_guardrails.md", "docs/ux/02_design_spec_and_guardrails.md"),
    ("docs/ux/03_evaluation_playbook.md", "docs/ux/03_evaluation_playbook.md"),
    ("docs/ux/design_tokens.json", "docs/ux/design_tokens.json"),
    ("docs/ux/app_ux_profile.template.md", "docs/ux/app_ux_profile.template.md"),
]

# Additional UX rubrics & skills synced to standard factory apps (MintStax keeps its TCG-tailored rubric).
STANDARD_APP_UX_EXTRA_SYNC_MAP: list[tuple[str, str]] = [
    ("docs/ux/usability_rubric.md", "docs/ux/usability_rubric.md"),
    ("docs/ux/external_analyst_framework.md", "docs/ux/external_analyst_framework.md"),
    ("docs/ux/design_system.md", "docs/ux/design_system.md"),
    (
        ".agents/skills/app-feature-builder/references/ux-craft-playbook.md",
        ".agents/skills/app-feature-builder/references/ux-craft-playbook.md",
    ),
    (".agents/skills/app-ux-studio/SKILL.md", ".agents/skills/app-ux-studio/SKILL.md"),
    (".agents/skills/app-external-analyst/SKILL.md", ".agents/skills/app-external-analyst/SKILL.md"),
    (".agents/skills/app-brand-and-scaffold/SKILL.md", ".agents/skills/app-brand-and-scaffold/SKILL.md"),
]


def _is_mintstax_repo(repo_dir: Path) -> bool:
    cfg = repo_dir / "app_factory.yaml"
    if not cfg.exists():
        return False
    text = cfg.read_text(encoding="utf-8", errors="ignore")
    return "com.mintstax.tcgscanner" in text or repo_dir.name.lower() == "mintstax"


def _build_sync_mapping(is_mintstax: bool, include_ux: bool, ux_only: bool) -> list[tuple[str, str]]:
    mapping: list[tuple[str, str]] = []
    if not ux_only:
        mapping.extend(MINTSTAX_SAFE_SYNC_MAP if is_mintstax else STANDARD_APP_SYNC_MAP)
    if include_ux or ux_only:
        mapping.extend(UX_CORE_SYNC_MAP)
        if not is_mintstax:
            mapping.extend(STANDARD_APP_UX_EXTRA_SYNC_MAP)
    return mapping


def discover_target_repos(workspace: Path, filter_names: set[str] | None) -> list[Path]:
    targets: list[Path] = []
    if not workspace.is_dir():
        return targets
    for child in sorted(workspace.iterdir()):
        if not child.is_dir():
            continue
        if child.resolve() == FACTORY_ROOT.resolve():
            continue
        if not (child / "app_factory.yaml").exists():
            continue
        if filter_names and child.name not in filter_names:
            continue
        targets.append(child)
    return targets


def _collect_kit_sync_mapping(repo_dir: Path, is_mintstax: bool) -> list[tuple[str, str]]:
    """Build relative file mappings for packages/kit_* synced from consumer-app-factory."""
    from factory_init import select_reusable_kits
    from validate_factory_config import load_yaml_file

    cfg_path = repo_dir / "app_factory.yaml"
    if not cfg_path.exists():
        return []
    cfg = load_yaml_file(cfg_path)
    selected = select_reusable_kits(cfg)
    if is_mintstax:
        # MintStax keeps its bespoke UI/subscription/domain layers and consumes the
        # extracted core domain, vision & vault kits directly.
        selected = [
            k for k in selected if k in {"kit_core_domain", "kit_vision_index", "kit_vault_core"}
        ]

    pairs: list[tuple[str, str]] = []
    for kit in selected:
        kit_src = FACTORY_ROOT / "packages" / kit
        if not kit_src.is_dir():
            continue
        for f in sorted(kit_src.rglob("*")):
            if not f.is_file():
                continue
            rel = f.relative_to(FACTORY_ROOT).as_posix()
            if "/.dart_tool/" in rel or rel.endswith("/pubspec.lock"):
                continue
            pairs.append((rel, rel))
    return pairs


def sync_repo(
    repo_dir: Path,
    dry_run: bool,
    include_ux: bool = False,
    ux_only: bool = False,
    include_kits: bool = False,
    kits_only: bool = False,
) -> dict:
    is_mintstax = _is_mintstax_repo(repo_dir)
    mapping: list[tuple[str, str]] = []
    if not kits_only:
        mapping.extend(_build_sync_mapping(is_mintstax, include_ux=include_ux, ux_only=ux_only))
    if include_kits or kits_only:
        mapping.extend(_collect_kit_sync_mapping(repo_dir, is_mintstax=is_mintstax))
    profile = "mintstax-safe" if is_mintstax else "standard-factory-app"

    updated: list[str] = []
    unchanged: list[str] = []
    missing_src: list[str] = []

    for src_rel, dst_rel in mapping:
        src = FACTORY_ROOT / src_rel
        dst = repo_dir / dst_rel
        if not src.exists():
            missing_src.append(src_rel)
            continue

        src_bytes = src.read_bytes()
        if (
            dst_rel == "docs/ux/02_design_spec_and_guardrails.md"
            and is_mintstax
            and not (repo_dir / "docs/ux/design_system.md").exists()
        ):
            src_text = src_bytes.decode("utf-8").replace(
                "> - Full component catalogue (18 patterns): [`design_system.md`](design_system.md)  ",
                "> - App-specific UX profile & density overrides: [`app_ux_profile.md`](app_ux_profile.md)  ",
            )
            src_bytes = src_text.encode("utf-8")

        if dst.exists() and dst.read_bytes() == src_bytes:
            unchanged.append(dst_rel)
            continue

        updated.append(dst_rel)
        if not dry_run:
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(src_bytes)
            shutil.copystat(src, dst)
            if dst.suffix == ".sh" or src_bytes.startswith(b"#!"):
                mode = dst.stat().st_mode
                dst.chmod(mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    return {
        "repo": repo_dir.name,
        "profile": profile,
        "updated": updated,
        "unchanged": unchanged,
        "missing_src": missing_src,
    }


def verify_repo(repo_dir: Path) -> tuple[bool, str]:
    # 1. Bash syntax check on synced shell scripts
    for sh in ("tool/antigravity_warmup.sh", "tool/setup_self_hosted_turbo_runner.sh", "tool/fast_check.sh"):
        p = repo_dir / sh
        if p.exists():
            res = subprocess.run(["bash", "-n", str(p)], capture_output=True, text=True)
            if res.returncode != 0:
                return False, f"bash -n failed on {sh}: {res.stderr.strip()}"

    # 2. Validate app_factory.yaml
    validator = repo_dir / "tool/validate_factory_config.py"
    if validator.exists():
        res = subprocess.run(
            [sys.executable, str(validator), "--config", "app_factory.yaml"],
            cwd=repo_dir,
            capture_output=True,
            text=True,
        )
        if res.returncode != 0:
            return False, f"validate_factory_config failed: {res.stdout.strip()} {res.stderr.strip()}"

    return True, "ok"


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync shared DX/CI/UX/Kit SSoT files from consumer-app-factory to sibling repos.")
    parser.add_argument("--workspace", default=str(FACTORY_ROOT.parent), help="Parent directory containing sibling repos")
    parser.add_argument("--repos", default="", help="Comma-separated list of repo folder names to sync")
    parser.add_argument("--dry-run", action="store_true", help="Show planned changes without writing files")
    parser.add_argument("--check", action="store_true", help="Check for drift without writing; exit non-zero if any repo is out of sync")
    parser.add_argument("--include-ux", action="store_true", help="Also sync Consolidated UX Framework v2.0 SSoT docs & UX skills")
    parser.add_argument("--ux-only", action="store_true", help="Sync ONLY Consolidated UX Framework v2.0 SSoT docs & UX skills")
    parser.add_argument("--include-kits", action="store_true", help="Also sync reusable Dart kits (packages/kit_*) selected by app_factory.yaml")
    parser.add_argument("--kits-only", action="store_true", help="Sync ONLY reusable Dart kits (packages/kit_*) selected by app_factory.yaml")
    parser.add_argument("--verify", action="store_true", help="Run bash -n and validate_factory_config.py in each target repo")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit JSON summary")
    args = parser.parse_args()

    dry_run = args.dry_run or args.check
    filter_names = {r.strip() for r in args.repos.split(",") if r.strip()} or None
    workspace = Path(args.workspace).resolve()
    targets = discover_target_repos(workspace, filter_names)

    if not targets:
        print(f"[sync_all_repos] No target app repos found under {workspace}", file=sys.stderr)
        return 1

    results: list[dict] = []
    any_error = False

    for repo_dir in targets:
        report = sync_repo(
            repo_dir,
            dry_run=dry_run,
            include_ux=args.include_ux,
            ux_only=args.ux_only,
            include_kits=args.include_kits,
            kits_only=args.kits_only,
        )
        if args.verify:
            ok, msg = verify_repo(repo_dir)
            report["verified"] = ok
            report["verify_message"] = msg
            if not ok:
                any_error = True
        if report["missing_src"]:
            any_error = True
        if args.check and report["updated"]:
            any_error = True
        results.append(report)

    if args.as_json:
        print(json.dumps({"dry_run": dry_run, "check": args.check, "results": results}, indent=2))
    else:
        mode = "CHECK" if args.check else ("DRY-RUN" if dry_run else "SYNC")
        for r in results:
            upd = len(r["updated"])
            ver = ""
            if "verified" in r:
                ver = " | verify=PASS" if r["verified"] else f" | verify=FAIL ({r['verify_message']})"
            print(f"[sync_all_repos:{mode}] {r['repo']} ({r['profile']}): updated={upd}, unchanged={len(r['unchanged'])}{ver}")
            for f in r["updated"]:
                print(f"  + {f}")

    return 1 if any_error else 0


if __name__ == "__main__":
    raise SystemExit(main())
