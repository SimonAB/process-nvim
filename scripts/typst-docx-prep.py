#!/usr/bin/env python3
"""Preprocess a Typst manuscript for Pandoc DOCX export.

Handles @local/margin-todos (#flag, #todo, #todo_summary, #list_of_todos,
render_page_margin_notes) cleanly so Pandoc's Typst reader never crashes on
@local imports or Typst 0.12+ context/counter.get() calls.

Modes:
  --comments  Keep flagged prose intact and emit inline markers that
              typst-docx-comments.lua converts into native Word margin comments.
  --clean     Unwrap #flag(...)[prose] to plain prose and strip #todo items.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path


def _skip_string(text: str, pos: int) -> int:
    """Advance past a double-quoted Typst string starting at pos."""
    i = pos + 1
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "\\":
            i += 2
            continue
        if ch == '"':
            return i + 1
        i += 1
    return n


def _match_balanced(text: str, pos: int, open_ch: str, close_ch: str) -> tuple[str, int] | None:
    """Return (inner_text, end_pos) for a balanced delimiter starting at pos."""
    if pos >= len(text) or text[pos] != open_ch:
        return None
    depth = 0
    i = pos
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == '"':
            i = _skip_string(text, i)
            continue
        if ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
            if depth == 0:
                return text[pos + 1 : i], i + 1
        i += 1
    return None


def _extract_named_str(args: str, key: str) -> str | None:
    m = re.search(rf'\b{key}\s*:\s*"((?:[^"\\]|\\.)*)"', args)
    if not m:
        return None
    return m.group(1).replace('\\"', '"').replace("\\n", " ")


def _extract_positional_str(args: str) -> str | None:
    m = re.match(r'\s*"((?:[^"\\]|\\.)*)"', args)
    if not m:
        return None
    return m.group(1).replace('\\"', '"')


def _strip_margin_todo_boilerplate(text: str) -> str:
    # Strip @local/margin-todos imports
    text = re.sub(r'^\s*#import\s+"@local/margin-todos:[^"]*"[^\n]*\n?', "", text, flags=re.MULTILINE)
    # Strip foreground: render_page_margin_notes(...)
    text = re.sub(r'foreground\s*:\s*render_page_margin_notes\([^)]*\)\s*,?', "", text)
    # Strip #todo_summary(...) and #list_of_todos()
    text = re.sub(r'^\s*#?(?:todo_summary|list_of_todos)\([^)]*\)\s*\n?', "", text, flags=re.MULTILINE)
    text = re.sub(r'^\s*#let\s+list_of_todos\([^)]*\)\s*=\s*todo_summary\([^)]*\)\s*\n?', "", text, flags=re.MULTILINE)
    return text


def _rewrite_macros(text: str, mode: str, comments: list[dict[str, str]]) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    in_fence = False

    while i < n:
        # Track fenced code blocks so we never touch code examples
        if (i == 0 or text[i - 1] == "\n") and text.startswith("```", i):
            in_fence = not in_fence
            end_line = text.find("\n", i)
            if end_line == -1:
                out.append(text[i:])
                break
            out.append(text[i : end_line + 1])
            i = end_line + 1
            continue

        if not in_fence and text[i] == "#":
            m = re.match(r"#(flag|todo)(?=\s*[\(\[])", text[i:])
            if m:
                kind = m.group(1)
                j = i + len(m.group(0))
                while j < n and text[j] in " \t":
                    j += 1

                args_str = ""
                if j < n and text[j] == "(":
                    res = _match_balanced(text, j, "(", ")")
                    if res is not None:
                        args_str, j = res
                        while j < n and text[j] in " \t":
                            j += 1

                body_str = ""
                second_body_str = None
                if j < n and text[j] == "[":
                    res = _match_balanced(text, j, "[", "]")
                    if res is not None:
                        body_str, j = res
                        k = j
                        while k < n and text[k] in " \t":
                            k += 1
                        if kind == "todo" and k < n and text[k] == "[":
                            res2 = _match_balanced(text, k, "[", "]")
                            if res2 is not None:
                                second_body_str, j = res2

                tag = _extract_named_str(args_str, "tag")
                if not tag and body_str:
                    tag = _extract_positional_str(args_str)
                tag = tag or "Action"
                title = _extract_named_str(args_str, "title") or _extract_named_str(args_str, "note")
                pos_body = _extract_positional_str(args_str) if not body_str else None
                effective_body = body_str if body_str else (pos_body or "")

                # 2-arg `#todo[prose][note]` behaves identically to `#flag(title: note)[prose]`
                is_anchored = (kind == "flag") or (second_body_str is not None)
                if second_body_str is not None:
                    title = second_body_str.strip()

                if mode == "clean":
                    if is_anchored:
                        out.append(effective_body)
                    # standalone #todo is omitted completely in clean mode
                else:
                    cid = str(len(comments) + 1)
                    if is_anchored:
                        note_text = title if title else effective_body
                        comments.append({"id": cid, "tag": tag, "text": f"[{tag}] {note_text}"})
                        out.append(f"CMTSTART{cid}END{effective_body}CMTSTOP{cid}END")
                    else:
                        note_text = f"{title}: {effective_body}".strip(": ") if title else effective_body
                        comments.append({"id": cid, "tag": tag, "text": f"[TODO · {tag}] {note_text}"})
                        out.append(f"CMTSTART{cid}END[TODO: {tag}]CMTSTOP{cid}END")

                i = j
                continue

        out.append(text[i])
        i += 1

    return "".join(out)


def _strip_context_blocks(text: str) -> str:
    """Strip Typst 0.12+/0.14+ layout constructs (`header`/`footer: context { ... }`
    and `par.line(...)`) that Pandoc's typst-hs reader cannot evaluate."""
    for key in ("header", "footer"):
        while True:
            m = re.search(rf'\b{key}\s*:\s*context\s*\{{', text)
            if not m:
                break
            brace_pos = m.end() - 1
            res = _match_balanced(text, brace_pos, "{", "}")
            if res is None:
                break
            _, end_pos = res
            while end_pos < len(text) and text[end_pos] in " \t,":
                end_pos += 1
            text = text[: m.start()] + text[end_pos:]
    # Strip `show ...: set par.line(...)` and `#?set par.line(...)`
    text = re.sub(r'^\s*#?show\b[^\n]*:\s*set\s+par\.line\([^\n]*\)\s*\n?', "", text, flags=re.MULTILINE)
    while True:
        m = re.search(r'#?set\s+par\.line\s*\(', text)
        if not m:
            break
        paren_pos = m.end() - 1
        res = _match_balanced(text, paren_pos, "(", ")")
        if res is None:
            break
        _, end_pos = res
        text = text[: m.start()] + text[end_pos:]
    return text


def _patch_local_template_imports(text: str, src_dir: Path, created_temps: list[Path]) -> str:
    """If the file imports a local template that itself imports @local/margin-todos
    or uses context counter.get() in page headers/footers, write a Pandoc-safe
    sibling copy of that template and rewrite the import."""
    def repl(m: re.Match[str]) -> str:
        rel_path = m.group(1)
        if rel_path.startswith("@"):
            return m.group(0)
        tpl = (src_dir / rel_path).resolve()
        if not tpl.is_file():
            return m.group(0)
        tpl_text = tpl.read_text(encoding="utf-8")
        if (
            "@local/margin-todos" not in tpl_text
            and "render_page_margin_notes" not in tpl_text
            and "counter(" not in tpl_text
        ):
            return m.group(0)
        patched = _strip_margin_todo_boilerplate(tpl_text)
        patched = _strip_context_blocks(patched)
        patched = re.sub(r"nojss\s*:\s*_nojss_cli", "nojss: false", patched)
        safe_path = tpl.parent / ("._pandoc_" + tpl.name)
        safe_path.write_text(patched, encoding="utf-8")
        created_temps.append(safe_path)
        rel_safe = Path(rel_path).with_name("._pandoc_" + Path(rel_path).name).as_posix()
        return m.group(0).replace(f'"{rel_path}"', f'"{rel_safe}"')

    return re.sub(r'#import\s+"([^"]+)"', repl, text)


def _resolve_typst_crossrefs(text: str) -> str:
    """Resolve Typst @fig:*, @tbl:*, and @eq:* cross-references to numbered labels
    (Figure N, Table N, Equation N) before Pandoc runs, since Pandoc's typst-hs
    reader leaves them as unresolved `[fig:id]` links."""
    names = {"fig": "Figure", "tbl": "Table", "eq": "Equation"}
    counts = dict.fromkeys(names, 0)
    mapping: dict[str, str] = {}

    # Scan labels in document order: <fig:...>, <tbl:...>, <eq:...>
    for m in re.finditer(r"<((?:fig|tbl|eq):[A-Za-z0-9_.-]+)>", text):
        label = m.group(1)
        if label in mapping:
            continue
        kind = label.split(":", 1)[0]
        counts[kind] += 1
        mapping[label] = f"{names[kind]} {counts[kind]}"

    if not mapping:
        return text

    def repl(m: re.Match[str]) -> str:
        label = m.group(1)
        return mapping.get(label, m.group(0))

    return re.sub(r"@((?:fig|tbl|eq):[A-Za-z0-9_.-]+)\b", repl, text)


def _normalise_word_math(text: str) -> str:
    """Keep both strokes of the independence relation in Word's math font."""
    return re.sub(r"\$[^$]+\$", lambda m: m.group().replace("⫫", "⊥⊥"), text)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("input_typ", type=Path)
    ap.add_argument("output_typ", type=Path)
    ap.add_argument("--mode", choices=["comments", "clean"], default="comments")
    ap.add_argument("--comments-json", type=Path, default=None)
    ap.add_argument("--temps-manifest", type=Path, default=None)
    args = ap.parse_args()

    raw = args.input_typ.read_text(encoding="utf-8")
    comments: list[dict[str, str]] = []
    created_temps: list[Path] = []
    cleaned = _strip_margin_todo_boilerplate(raw)
    cleaned = _strip_context_blocks(cleaned)
    cleaned = _rewrite_macros(cleaned, args.mode, comments)
    cleaned = _resolve_typst_crossrefs(cleaned)
    cleaned = _normalise_word_math(cleaned)
    cleaned = _patch_local_template_imports(cleaned, args.input_typ.parent, created_temps)

    args.output_typ.write_text(cleaned, encoding="utf-8")
    if args.comments_json is not None:
        args.comments_json.write_text(json.dumps(comments, ensure_ascii=False), encoding="utf-8")
    if args.temps_manifest is not None:
        args.temps_manifest.write_text("\n".join(p.as_posix() for p in created_temps), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
