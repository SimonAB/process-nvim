#!/usr/bin/env python3
"""Bidirectional Typst <-> LaTeX converter preserving the 7 canonical editorial TODOs.

Canonical 7-tag bijection:
  Edit    <-> \\edit{...}
  Add     <-> \\add{...}
  Tighten <-> \\tighten{...}
  Clarify <-> \\clarify{...}
  Ref     <-> \\checkref{...}
  Verify  <-> \\verify{...}
  Delete  <-> \\delete{...}

Anchored prose annotations:
  Typst:  #todo("Clarify")[prose][note]
  LaTeX:  \\sabhl{prose}\\clarify{note}   (also recognises \\hl{prose}\\clarify{note})

Usage:
  convert-todos.py typ2tex input.typ output.tex [--clean]
  convert-todos.py tex2typ input.tex output.typ [--clean]
"""

from __future__ import annotations

import argparse
import re
import subprocess
import tempfile
from pathlib import Path

TAG_TO_LATEX = {
    "Edit": "edit",
    "Action": "edit",
    "Add": "add",
    "Tighten": "tighten",
    "Reframe": "tighten",
    "Clarify": "clarify",
    "Code": "clarify",
    "Ref": "checkref",
    "Citation": "checkref",
    "Verify": "verify",
    "Check": "verify",
    "Delete": "delete",
    "Cut": "delete",
}

LATEX_TO_TAG = {
    "edit": "Edit",
    "add": "Add",
    "tighten": "Tighten",
    "clarify": "Clarify",
    "checkref": "Ref",
    "verify": "Verify",
    "delete": "Delete",
}


def _match_balanced(text: str, pos: int, open_ch: str, close_ch: str) -> tuple[str, int] | None:
    if pos >= len(text) or text[pos] != open_ch:
        return None
    depth = 0
    i = pos
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "\\" and open_ch == "{":
            i += 2
            continue
        if ch == '"' and open_ch != "{":
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                elif text[i] == '"':
                    i += 1
                    break
                else:
                    i += 1
            continue
        if ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
            if depth == 0:
                return text[pos + 1 : i], i + 1
        i += 1
    return None


def _extract_typst_todos(text: str, clean: bool) -> tuple[str, dict[str, str]]:
    """Replace #todo/#flag in Typst with opaque tokens; return (rewritten, token -> latex)."""
    tokens: dict[str, str] = {}
    out: list[str] = []
    i = 0
    n = len(text)
    in_fence = False

    while i < n:
        if (i == 0 or text[i - 1] == "\n") and text.startswith("```", i):
            in_fence = not in_fence
            nl = text.find("\n", i)
            end = n if nl == -1 else nl + 1
            out.append(text[i:end])
            i = end
            continue

        if not in_fence and text[i] == "#":
            m = re.match(r"#(todo|flag)(?=\s*[\(\[])", text[i:])
            if m:
                kind = m.group(1)
                j = i + len(m.group(0))
                while j < n and text[j] in " \t":
                    j += 1
                args_str = ""
                if j < n and text[j] == "(":
                    res = _match_balanced(text, j, "(", ")")
                    if res:
                        args_str, j = res
                        while j < n and text[j] in " \t":
                            j += 1
                b1, b2 = "", None
                if j < n and text[j] == "[":
                    res = _match_balanced(text, j, "[", "]")
                    if res:
                        b1, j = res
                        k = j
                        while k < n and text[k] in " \t":
                            k += 1
                        if kind == "todo" and k < n and text[k] == "[":
                            res2 = _match_balanced(text, k, "[", "]")
                            if res2:
                                b2, j = res2

                m_tag = re.search(r'\btag\s*:\s*"([^"]*)"', args_str)
                tag = m_tag.group(1) if m_tag else None
                if not tag and b1:
                    m_pos = re.match(r'\s*"([^"]*)"', args_str)
                    if m_pos:
                        tag = m_pos.group(1)
                tag = tag or "Edit"
                cmd = TAG_TO_LATEX.get(tag, "edit")

                m_title = re.search(r'\b(?:title|note)\s*:\s*"([^"]*)"', args_str)
                title = m_title.group(1) if m_title else None

                pos_str = None
                if not b1:
                    m_ps = re.match(r'\s*"((?:[^"\\]|\\.)*)"\s*$', args_str)
                    if m_ps:
                        pos_str = m_ps.group(1)

                is_anchored = (kind == "flag") or (b2 is not None)
                if is_anchored:
                    prose = b1
                    note = b2 if b2 is not None else (title or "")
                    if clean:
                        out.append(prose)
                    else:
                        tok = f"TODOTOK{len(tokens) + 1}X"
                        tokens[tok] = f"\\sabhl{{{prose}}}\\{cmd}{{{note}}}"
                        out.append(tok)
                else:
                    note = b1 if b1 else (pos_str or "")
                    if title:
                        note = f"{title}: {note}".strip(": ")
                    if not clean:
                        tok = f"TODOTOK{len(tokens) + 1}X"
                        tokens[tok] = f"\\{cmd}{{{note}}}"
                        out.append(tok)

                i = j
                continue

        out.append(text[i])
        i += 1

    rewritten = "".join(out)
    rewritten = re.sub(r'^\s*#import\s+"@local/margin-todos:[^"]*"[^\n]*\n?', "", rewritten, flags=re.MULTILINE)
    rewritten = re.sub(r'foreground\s*:\s*render_page_margin_notes\([^)]*\)\s*,?', "", rewritten)
    rewritten = re.sub(r'^\s*#?(?:todo_summary|list_of_todos)\([^)]*\)\s*\n?', "", rewritten, flags=re.MULTILINE)
    return rewritten, tokens


def _extract_latex_todos(text: str, clean: bool) -> tuple[str, dict[str, str]]:
    """Replace VimTeX proofreading macros in LaTeX with opaque tokens; return (rewritten, token -> typst)."""
    tokens: dict[str, str] = {}
    out: list[str] = []
    i = 0
    n = len(text)
    cmds_alt = "|".join(LATEX_TO_TAG.keys())

    while i < n:
        if text[i] == "\\":
            # Anchored highlight + macro: \sabhl{prose}\clarify{note} or \hl{prose}\clarify{note}
            m_hl = re.match(r"\\(?:sabhl|hl)\s*(?=\{)", text[i:])
            if m_hl:
                j = i + len(m_hl.group(0))
                res_p = _match_balanced(text, j, "{", "}")
                if res_p:
                    prose, j2 = res_p
                    k = j2
                    while k < n and text[k] in " \t":
                        k += 1
                    m_cmd = re.match(rf"\\({cmds_alt})\s*(?=\{{)", text[k:])
                    if m_cmd:
                        cmd_name = m_cmd.group(1)
                        res_n = _match_balanced(text, k + len(m_cmd.group(0)), "{", "}")
                        if res_n:
                            note, j3 = res_n
                            if clean:
                                out.append(prose)
                            else:
                                tag = LATEX_TO_TAG[cmd_name]
                                tok = f"TODOTOK{len(tokens) + 1}X"
                                tokens[tok] = f'#todo("{tag}")[{prose}][{note}]'
                                out.append(tok)
                            i = j3
                            continue

            # Standalone macro: \edit{...}, \add{...}, \tighten{...}, \clarify{...}, \checkref{...}, \verify{...}, \delete{...}
            m_cmd = re.match(rf"\\({cmds_alt})\s*(?=\{{)", text[i:])
            if m_cmd:
                cmd_name = m_cmd.group(1)
                res_n = _match_balanced(text, i + len(m_cmd.group(0)), "{", "}")
                if res_n:
                    note, j2 = res_n
                    if not clean:
                        tag = LATEX_TO_TAG[cmd_name]
                        tok = f"TODOTOK{len(tokens) + 1}X"
                        tokens[tok] = f'#todo("{tag}")[{note}]'
                        out.append(tok)
                    i = j2
                    continue

        out.append(text[i])
        i += 1

    return "".join(out), tokens


def run_convert(direction: str, src: Path, dst: Path, clean: bool) -> int:
    raw = src.read_text(encoding="utf-8")
    if direction == "typ2tex":
        prepped, tokens = _extract_typst_todos(raw, clean)
        from_fmt, to_fmt, suffix = "typst", "latex", ".typ"
    else:
        prepped, tokens = _extract_latex_todos(raw, clean)
        from_fmt, to_fmt, suffix = "latex", "typst", ".tex"

    with tempfile.NamedTemporaryFile("w", suffix=suffix, dir=src.parent, delete=False, encoding="utf-8") as tf:
        tf.write(prepped)
        tmp_path = Path(tf.name)

    try:
        res = subprocess.run(
            ["pandoc", "-f", from_fmt, "-t", to_fmt, str(tmp_path)],
            capture_output=True,
            text=True,
            check=True,
        )
        converted = res.stdout
    finally:
        tmp_path.unlink(missing_ok=True)

    for tok, replacement in tokens.items():
        converted = converted.replace(tok, replacement)

    dst.write_text(converted, encoding="utf-8")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Convert Typst <-> LaTeX preserving 7 canonical TODO tags.")
    ap.add_argument("direction", choices=["typ2tex", "tex2typ"])
    ap.add_argument("input", type=Path)
    ap.add_argument("output", type=Path)
    ap.add_argument("--clean", action="store_true", help="Strip TODOs and unwrap anchored prose.")
    args = ap.parse_args()
    return run_convert(args.direction, args.input, args.output, args.clean)


if __name__ == "__main__":
    raise SystemExit(main())
