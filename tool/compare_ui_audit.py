#!/usr/bin/env python3
"""Compare Before vs. After headless UI audit directories (zero-vision-token previews).

Matches PNG screenshots across <before_dir> and <after_dir>, computes exact
changed-pixel percentages, writes side-by-side BEFORE | AFTER comparison PNGs
for chat artifact embedding (0 vision tokens spent), compares optional
audit_report.json severity counts, and writes diff_summary.json + diff_report.md.

Uses Pillow (PIL) when available for crisp header banners and falls back to a
zero-dependency pure-stdlib PNG codec (8-bit RGB/RGBA, filters 0-4) so it works
out of the box on stock Python 3.12 CI runners.

Usage:
  python3 tool/compare_ui_audit.py build/ui_before build/ui_after \\
    --out build/ui_diff [--fail-on-regression]
"""

from __future__ import annotations

import argparse
import json
import struct
import sys
import zlib
from pathlib import Path
from typing import Any

try:
    from PIL import Image, ImageDraw  # type: ignore
except ImportError:  # pragma: no cover - exercised via _force_stdlib=True in tests
    Image = None
    ImageDraw = None

from score_ux_audit import score_audit_report

_PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
_GAP_PX = 16
_HEADER_PX = 28


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def _read_png_stdlib(path: Path) -> tuple[int, int, bytearray]:
    """Decode an 8-bit non-interlaced RGB or RGBA PNG into (width, height, rgba_bytes)."""
    data = path.read_bytes()
    if len(data) < 8 or data[:8] != _PNG_SIGNATURE:
        raise ValueError(f"Not a PNG file: {path}")

    pos = 8
    width = height = bit_depth = color_type = interlace = 0
    idat_parts: list[bytes] = []

    while pos + 8 <= len(data):
        length, ctype = struct.unpack(">I4s", data[pos : pos + 8])
        pos += 8
        chunk = data[pos : pos + length]
        pos += length + 4  # skip CRC
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filt, interlace = struct.unpack(">IIBBBBB", chunk)
        elif ctype == b"IDAT":
            idat_parts.append(chunk)
        elif ctype == b"IEND":
            break

    if bit_depth != 8 or interlace != 0 or color_type not in (2, 6):
        raise ValueError(
            f"Unsupported stdlib PNG format in {path} (bit_depth={bit_depth}, color_type={color_type}, interlace={interlace})"
        )

    bpp = 3 if color_type == 2 else 4
    stride = width * bpp
    raw = zlib.decompress(b"".join(idat_parts))

    rgba = bytearray(width * height * 4)
    prev = bytearray(stride)
    src = 0
    for y in range(height):
        ftype = raw[src]
        src += 1
        row = bytearray(raw[src : src + stride])
        src += stride
        if ftype == 1:  # Sub
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif ftype == 2:  # Up
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif ftype == 3:  # Average
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ftype == 4:  # Paeth
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                up_left = prev[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + _paeth(left, up, up_left)) & 0xFF
        elif ftype != 0:
            raise ValueError(f"Unknown PNG filter type {ftype} in {path}")
        prev = row

        out_row = y * width * 4
        if bpp == 4:
            rgba[out_row : out_row + width * 4] = row
        else:
            for x in range(width):
                si = x * 3
                di = out_row + x * 4
                rgba[di] = row[si]
                rgba[di + 1] = row[si + 1]
                rgba[di + 2] = row[si + 2]
                rgba[di + 3] = 255

    return width, height, rgba


def _png_chunk(ctype: bytes, payload: bytes) -> bytes:
    crc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
    return struct.pack(">I", len(payload)) + ctype + payload + struct.pack(">I", crc)


def _write_png_stdlib(path: Path, width: int, height: int, rgba: bytes | bytearray) -> None:
    """Encode an 8-bit RGBA image as a lossless PNG using Python stdlib only."""
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    stride = width * 4
    scanlines = bytearray()
    for y in range(height):
        scanlines.append(0)  # Filter type 0 (None)
        start = y * stride
        scanlines.extend(rgba[start : start + stride])
    idat = zlib.compress(bytes(scanlines), level=6)
    png_bytes = _PNG_SIGNATURE + _png_chunk(b"IHDR", ihdr) + _png_chunk(b"IDAT", idat) + _png_chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png_bytes)


def _load_rgba(path: Path, force_stdlib: bool = False) -> tuple[int, int, bytes]:
    if Image is not None and not force_stdlib:
        with Image.open(path) as im:
            conv = im.convert("RGBA")
            return conv.width, conv.height, conv.tobytes()
    w, h, buf = _read_png_stdlib(path)
    return w, h, bytes(buf)


def _compute_pixel_diff_pct(
    w1: int, h1: int, b1: bytes, w2: int, h2: int, b2: bytes, channel_tolerance: int = 2
) -> tuple[float, int, int]:
    """Return (changed_pct, changed_pixels, total_pixels)."""
    max_w = max(w1, w2)
    max_h = max(h1, h2)
    total = max_w * max_h
    if total == 0:
        return 0.0, 0, 0

    if w1 == w2 and h1 == h2 and b1 == b2:
        return 0.0, 0, total

    changed = 0
    for y in range(max_h):
        for x in range(max_w):
            if x >= w1 or y >= h1 or x >= w2 or y >= h2:
                changed += 1
                continue
            i1 = (y * w1 + x) * 4
            i2 = (y * w2 + x) * 4
            if (
                abs(b1[i1] - b2[i2]) > channel_tolerance
                or abs(b1[i1 + 1] - b2[i2 + 1]) > channel_tolerance
                or abs(b1[i1 + 2] - b2[i2 + 2]) > channel_tolerance
                or abs(b1[i1 + 3] - b2[i2 + 3]) > channel_tolerance
            ):
                changed += 1

    pct = round((changed / total) * 100.0, 2)
    return pct, changed, total


def _compose_side_by_side(
    before_path: Path,
    after_path: Path,
    out_path: Path,
    delta_pct: float,
    force_stdlib: bool = False,
) -> tuple[int, int]:
    """Write side-by-side BEFORE | AFTER PNG and return (out_width, out_height)."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if Image is not None and ImageDraw is not None and not force_stdlib:
        with Image.open(before_path) as b_im, Image.open(after_path) as a_im:
            b_rgba = b_im.convert("RGBA")
            a_rgba = a_im.convert("RGBA")
            out_w = b_rgba.width + _GAP_PX + a_rgba.width
            out_h = _HEADER_PX + max(b_rgba.height, a_rgba.height)
            canvas = Image.new("RGBA", (out_w, out_h), (24, 24, 27, 255))
            draw = ImageDraw.Draw(canvas)
            draw.text((8, 7), "BEFORE", fill=(228, 228, 231, 255))
            draw.text((b_rgba.width + _GAP_PX + 8, 7), f"AFTER ({delta_pct:.2f}% diff)", fill=(167, 243, 208, 255))
            canvas.paste(b_rgba, (0, _HEADER_PX))
            canvas.paste(a_rgba, (b_rgba.width + _GAP_PX, _HEADER_PX))
            canvas.save(out_path, format="PNG")
            return out_w, out_h

    w1, h1, b1 = _read_png_stdlib(before_path)
    w2, h2, b2 = _read_png_stdlib(after_path)
    out_w = w1 + _GAP_PX + w2
    out_h = max(h1, h2)
    # Dark neutral background (#18181B) for the divider gap and height padding.
    canvas_buf = bytearray(b"\x18\x18\x1b\xff" * (out_w * out_h))

    for y in range(h1):
        dst = y * out_w * 4
        src = y * w1 * 4
        canvas_buf[dst : dst + w1 * 4] = b1[src : src + w1 * 4]

    x_offset = (w1 + _GAP_PX) * 4
    for y in range(h2):
        dst = y * out_w * 4 + x_offset
        src = y * w2 * 4
        canvas_buf[dst : dst + w2 * 4] = b2[src : src + w2 * 4]

    _write_png_stdlib(out_path, out_w, out_h, canvas_buf)
    return out_w, out_h


def _discover_pngs(root: Path) -> dict[str, Path]:
    if not root.exists():
        return {}
    return {
        str(p.relative_to(root)).replace("\\", "/"): p
        for p in sorted(root.rglob("*.png"))
        if p.is_file()
    }


def _score_report_if_present(root: Path) -> dict[str, Any] | None:
    report = root / "audit_report.json"
    if not report.is_file():
        return None
    data = json.loads(report.read_text(encoding="utf-8"))
    return score_audit_report(data)


def compare_audit_dirs(
    before_dir: Path,
    after_dir: Path,
    out_dir: Path,
    *,
    fail_on_regression: bool = False,
    force_stdlib: bool = False,
) -> dict[str, Any]:
    before_pngs = _discover_pngs(before_dir)
    after_pngs = _discover_pngs(after_dir)
    shared = sorted(set(before_pngs) & set(after_pngs))
    only_before = sorted(set(before_pngs) - set(after_pngs))
    only_after = sorted(set(after_pngs) - set(before_pngs))

    comparisons: list[dict[str, Any]] = []
    out_dir.mkdir(parents=True, exist_ok=True)

    for rel in shared:
        b_path = before_pngs[rel]
        a_path = after_pngs[rel]
        w1, h1, b1 = _load_rgba(b_path, force_stdlib=force_stdlib)
        w2, h2, b2 = _load_rgba(a_path, force_stdlib=force_stdlib)
        pct, changed_px, total_px = _compute_pixel_diff_pct(w1, h1, b1, w2, h2, b2)

        safe_name = rel.replace("/", "__")
        sbs_path = out_dir / f"sbs_{safe_name}"
        out_w, out_h = _compose_side_by_side(b_path, a_path, sbs_path, pct, force_stdlib=force_stdlib)

        comparisons.append(
            {
                "screen": rel,
                "changed_pct": pct,
                "changed_pixels": changed_px,
                "total_pixels": total_px,
                "before_size": [w1, h1],
                "after_size": [w2, h2],
                "side_by_side_png": str(sbs_path),
                "side_by_side_size": [out_w, out_h],
            }
        )

    before_sc = _score_report_if_present(before_dir)
    after_sc = _score_report_if_present(after_dir)
    regression = False
    metric_delta: dict[str, Any] | None = None

    if before_sc is not None and after_sc is not None:
        b_c = before_sc["severity_counts"]
        a_c = after_sc["severity_counts"]
        score_delta = round(after_sc["score_pct"] - before_sc["score_pct"], 1)
        s4_delta = a_c["S4"] - b_c["S4"]
        s3_delta = a_c["S3"] - b_c["S3"]
        regression = score_delta < 0 or s4_delta > 0 or s3_delta > 0
        metric_delta = {
            "before_score_pct": before_sc["score_pct"],
            "after_score_pct": after_sc["score_pct"],
            "score_delta": score_delta,
            "before_severities": b_c,
            "after_severities": a_c,
            "regression_detected": regression,
        }

    summary = {
        "before_dir": str(before_dir),
        "after_dir": str(after_dir),
        "out_dir": str(out_dir),
        "matched_pngs": len(shared),
        "changed_pngs": sum(1 for c in comparisons if c["changed_pct"] > 0.0),
        "only_in_before": only_before,
        "only_in_after": only_after,
        "metric_delta": metric_delta,
        "regression_detected": regression,
        "passed": not (fail_on_regression and regression),
        "comparisons": comparisons,
    }

    (out_dir / "diff_summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    (out_dir / "diff_report.md").write_text(render_diff_markdown(summary), encoding="utf-8")
    return summary


def render_diff_markdown(summary: dict[str, Any]) -> str:
    lines = [
        "# UI Before / After Comparison Report",
        "",
        f"- **Matched PNGs:** `{summary['matched_pngs']}` (`{summary['changed_pngs']}` visually changed)",
    ]
    md = summary.get("metric_delta")
    if md is not None:
        sign = "+" if md["score_delta"] > 0 else ""
        lines.append(
            f"- **UX Score Delta:** `{md['before_score_pct']}%` → `{md['after_score_pct']}%` (`{sign}{md['score_delta']}%`, regression=`{md['regression_detected']}`)"
        )
    lines.append("")

    if summary["comparisons"]:
        lines.extend(["| Screen | Pixel Diff | Side-by-Side PNG |", "| :--- | :---: | :--- |"])
        for c in summary["comparisons"]:
            lines.append(f"| `{c['screen']}` | `{c['changed_pct']:.2f}%` | `{c['side_by_side_png']}` |")
    else:
        lines.append("No matching PNG screenshots found between before and after directories.")

    if summary["only_in_before"]:
        lines.append(f"\n- **Only in before:** {', '.join(summary['only_in_before'])}")
    if summary["only_in_after"]:
        lines.append(f"\n- **Only in after:** {', '.join(summary['only_in_after'])}")

    lines.append("")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Before | After side-by-side PNG diffs for headless UI audits.")
    parser.add_argument("before_dir", help="Directory with baseline PNGs (and optional audit_report.json)")
    parser.add_argument("after_dir", help="Directory with updated PNGs (and optional audit_report.json)")
    parser.add_argument("--out", default="build/ui_diff", help="Output directory for side-by-side PNGs and reports")
    parser.add_argument("--fail-on-regression", action="store_true", help="Exit 1 if audit_report.json score regressed or S4/S3 increased")
    args = parser.parse_args()

    summary = compare_audit_dirs(
        Path(args.before_dir),
        Path(args.after_dir),
        Path(args.out),
        fail_on_regression=args.fail_on_regression,
    )
    print(
        f"[compare_ui_audit] matched={summary['matched_pngs']} changed={summary['changed_pngs']} "
        f"regression={summary['regression_detected']} out={summary['out_dir']}"
    )
    return 0 if summary["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
