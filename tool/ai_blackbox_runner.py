#!/usr/bin/env python3
"""Machine-driven black-box QA mission planner, state capturer & Maestro flow emitter.

Bridges natural-language end-user QA tasks (e.g. QA-*.md) with deterministic
Maestro YAML black-box flows without requiring app source-code access.

Subcommands:
  plan       Parse a natural-language QA markdown task into a bounded JSON mission.
  capture    Capture screenshot + accessibility hierarchy from a live Android device/emulator.
  emit-flow  Convert a recorded action trace JSON into a deterministic Maestro YAML flow.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import subprocess
import sys
from datetime import datetime, timezone


def resolve_app_id(repo_root: pathlib.Path, override: str | None) -> str:
    if override:
        return override
    cfg = repo_root / "app_factory.yaml"
    if cfg.exists():
        text = cfg.read_text(encoding="utf-8")
        for key in ("android_package", "bundle_id", "application_id", "app_id"):
            m = re.search(rf"^\s*{key}\s*:\s*['\"]?([A-Za-z0-9._-]+)['\"]?", text, re.MULTILINE)
            if m:
                return m.group(1)
    return "com.example.app"


def parse_qa_markdown(path: pathlib.Path) -> dict[str, object]:
    raw = path.read_text(encoding="utf-8")
    meta: dict[str, str] = {}
    body = raw
    if raw.startswith("---\n"):
        end = raw.find("\n---\n", 4)
        if end != -1:
            for line in raw[4:end].splitlines():
                if ":" in line and not line.lstrip().startswith("-"):
                    k, v = line.split(":", 1)
                    meta[k.strip()] = v.strip().strip("'\"")
            body = raw[end + 5 :]

    checklist: list[str] = []
    for line in body.splitlines():
        m = re.match(r"^\s*-\s*\[\s*\]\s*(.+)$", line)
        if m:
            item = m.group(1).strip()
            # Skip feedback checkbox lines at the bottom of QA templates.
            if any(marker in item for marker in ("Testet på ", "Fedt —", "Dårlig oplevelse", "Har en god idé")):
                continue
            if item.startswith(("💥", "❌", "📷", "💸", "🐢", "🤯", "🙈", "😫", "🎨", "🇩🇰", "💡", "📱", "🤖", "🔥", "💩")):
                continue
            checklist.append(item)

    return {
        "task_id": meta.get("id") or path.stem.split("_", 1)[0],
        "title": meta.get("title") or path.stem,
        "source_file": str(path),
        "max_steps": 30,
        "firewall": {
            "allow_source_code_access": False,
            "allowed_observations": ["screenshot_png", "accessibility_hierarchy_xml"],
        },
        "objectives": checklist,
        "generated_at": datetime.now(timezone.utc).isoformat(),
    }


def cmd_plan(args: argparse.Namespace) -> int:
    task_path = pathlib.Path(args.task).resolve()
    if not task_path.exists():
        print(f"ERROR: QA task file not found: {task_path}", file=sys.stderr)
        return 1
    repo_root = pathlib.Path(args.repo_root).resolve()
    mission = parse_qa_markdown(task_path)
    mission["app_id"] = resolve_app_id(repo_root, args.app_id)
    out_path = pathlib.Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(mission, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"[ai_blackbox_runner] Planned mission {mission['task_id']} ({len(mission['objectives'])} objectives) -> {out_path}")
    return 0


def cmd_capture(args: argparse.Namespace) -> int:
    out_dir = pathlib.Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    step = f"{args.step:02d}"
    png_path = out_dir / f"step_{step}.png"
    xml_path = out_dir / f"step_{step}_hierarchy.xml"

    adb_prefix = ["adb"]
    if args.device:
        adb_prefix += ["-s", args.device]

    # Capture PNG screenshot
    png_bytes = subprocess.check_output([*adb_prefix, "exec-out", "screencap", "-p"])
    png_path.write_bytes(png_bytes)

    # Capture Android UIAutomator accessibility hierarchy (includes Flutter Semantics identifiers)
    subprocess.check_call([*adb_prefix, "shell", "uiautomator", "dump", "/sdcard/window_dump.xml"])
    xml_bytes = subprocess.check_output([*adb_prefix, "exec-out", "cat", "/sdcard/window_dump.xml"])
    xml_path.write_bytes(xml_bytes)

    print(f"[ai_blackbox_runner] Captured step {step}: {png_path} + {xml_path}")
    return 0


def render_maestro_yaml(trace: dict[str, object]) -> str:
    app_id = str(trace.get("app_id") or "com.example.app")
    name = str(trace.get("name") or "Recorded Black-Box Flow")
    tags = trace.get("tags") or ["blackbox", "recorded"]
    steps = trace.get("steps") or []

    lines: list[str] = [
        f"appId: {app_id}",
        f'name: "{name}"',
        "tags:",
    ]
    for tag in tags:  # type: ignore[union-attr]
        lines.append(f"  - {tag}")
    lines.append("---")

    for step in steps:  # type: ignore[union-attr]
        if not isinstance(step, dict):
            continue
        action = str(step.get("action") or "")
        if action == "launchApp":
            if step.get("clearState"):
                lines.extend(["- launchApp:", "    clearState: true"])
            else:
                lines.append("- launchApp")
        elif action == "stopApp":
            lines.append("- stopApp")
        elif action in ("tapOn", "assertVisible", "assertNotVisible"):
            if "id" in step:
                lines.extend([f"- {action}:", f'    id: "{step["id"]}"'])
            elif "text" in step:
                lines.extend([f"- {action}:", f'    text: "{step["text"]}"'])
        elif action == "inputText":
            lines.append(f'- inputText: "{step.get("value", "")}"')
        elif action == "pressKey":
            lines.append(f'- pressKey: {step.get("value", "Enter")}')
        elif action == "hideKeyboard":
            lines.append("- hideKeyboard")
        elif action == "takeScreenshot":
            lines.append(f'- takeScreenshot: "{step.get("name", "screenshot")}"')
        elif action == "scroll":
            lines.append("- scroll")

    return "\n".join(lines) + "\n"


def cmd_emit_flow(args: argparse.Namespace) -> int:
    trace_path = pathlib.Path(args.trace)
    if not trace_path.exists():
        print(f"ERROR: Trace file not found: {trace_path}", file=sys.stderr)
        return 1
    trace = json.loads(trace_path.read_text(encoding="utf-8"))
    yaml_text = render_maestro_yaml(trace)
    out_path = pathlib.Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(yaml_text, encoding="utf-8")
    print(f"[ai_blackbox_runner] Emitted deterministic Maestro flow -> {out_path}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="AI black-box QA mission planner & Maestro flow emitter")
    sub = parser.add_subparsers(dest="command", required=True)

    p_plan = sub.add_parser("plan", help="Parse a QA markdown task into a bounded black-box mission JSON")
    p_plan.add_argument("--task", required=True, help="Path to QA-*.md task file")
    p_plan.add_argument("--out", required=True, help="Output mission JSON path")
    p_plan.add_argument("--repo-root", default=".", help="Repository root containing app_factory.yaml")
    p_plan.add_argument("--app-id", default=None, help="Optional override for app bundle/package ID")
    p_plan.set_defaults(func=cmd_plan)

    p_cap = sub.add_parser("capture", help="Capture live screenshot + accessibility hierarchy via adb")
    p_cap.add_argument("--out", required=True, help="Output directory for step PNG & XML")
    p_cap.add_argument("--step", type=int, default=1, help="Step sequence number")
    p_cap.add_argument("--device", default=None, help="Optional adb serial")
    p_cap.set_defaults(func=cmd_capture)

    p_emit = sub.add_parser("emit-flow", help="Compile a JSON action trace into a deterministic Maestro YAML flow")
    p_emit.add_argument("--trace", required=True, help="Input trace JSON path")
    p_emit.add_argument("--out", required=True, help="Output Maestro YAML path")
    p_emit.set_defaults(func=cmd_emit_flow)

    args = parser.parse_args()
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
