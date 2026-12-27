#!/usr/bin/env python3
"""Static audit of an App Intents-centric Swift codebase.

Checks the mechanical rules of intent-centric architecture — the ones that are
cheap to get wrong, invisible at build time, and expensive to find at runtime.
Every rule maps to a section in the skill's references/.

Usage:
    python3 audit_intents.py [ROOT] [--json] [--only RULE,RULE] [--skip RULE,RULE]
                             [--fail-on {error,warn,never}]
    python3 audit_intents.py [ROOT] --coverage   # which system surfaces are reached
    python3 audit_intents.py [ROOT] --gap        # intents that exist vs actions no intent reaches
    python3 audit_intents.py [ROOT] --gap --write-baseline intents-gap.json   # record triaged rows
    python3 audit_intents.py [ROOT] --gap --check intents-gap.json            # fail on untriaged rows

Exit status: 0 clean, 1 findings at or above --fail-on (default: error).

This is a grep-level tool, not a compiler. It is tuned for few false positives;
when it cannot decide, it stays quiet. Never treat a clean run as proof that the
runtime behaviour is correct — see app-intents-testing/SKILL.md for the ladder
that actually proves things (AppIntentsTesting -> Shortcuts -> Spotlight -> Siri).
"""

from __future__ import annotations

import argparse
import functools
import json
import os
import re
import sys
from dataclasses import dataclass, field
from typing import Iterable

SKIP_DIRS = {
    ".git", ".build", ".swiftpm", "build", "DerivedData", "Pods", "Carthage",
    "node_modules", ".venv", "vendor", ".index-build",
}

# ---------------------------------------------------------------------------
# model
# ---------------------------------------------------------------------------


@dataclass
class Finding:
    rule: str
    severity: str  # "error" | "warn"
    path: str
    line: int
    message: str
    hint: str = ""

    def as_dict(self) -> dict:
        return {
            "rule": self.rule,
            "severity": self.severity,
            "file": self.path,
            "line": self.line,
            "message": self.message,
            "hint": self.hint,
        }


@dataclass
class Decl:
    name: str
    kind: str  # struct | class | enum | actor | extension
    conformances: list[str]
    line: int


@dataclass
class SwiftFile:
    path: str          # repo-relative
    abspath: str
    text: str          # raw source, for reporting
    lines: list[str]   # raw lines, for reporting
    code: str          # comments + string contents blanked, for matching
    code_lines: list[str]
    target: str        # first path component (target / Packages)
    module: str | None  # module name when under Sources/<Module>/
    is_test: bool
    is_package: bool
    project: str | None = None  # closest directory holding an .xcodeproj (one app family per project)
    decls: list[Decl] = field(default_factory=list)

    # convenience -----------------------------------------------------------
    def find(self, pattern: str) -> list[tuple[int, str]]:
        """Return (1-indexed line number, raw line) for every code line matching pattern."""
        rx = re.compile(pattern)
        return [
            (i + 1, self.lines[i])
            for i, ln in enumerate(self.code_lines)
            if rx.search(ln)
        ]

    def has(self, pattern: str) -> bool:
        return re.search(pattern, self.code) is not None

    def code_find(self, pattern: str) -> list[tuple[int, str]]:
        """Same as find() but returns the blanked code line (safe to print)."""
        rx = re.compile(pattern)
        return [(i + 1, ln) for i, ln in enumerate(self.code_lines) if rx.search(ln)]

    def conformance_names(self) -> set[str]:
        out: set[str] = set()
        for d in self.decls:
            out.update(d.conformances)
        return out

    def declares_intent(self) -> bool:
        # `@AppIntent(schema:) struct Foo {}` declares no conformance in source.
        return any(c.endswith("Intent") for c in self.conformance_names()) or self.has(r"@AppIntent\s*\(")

    def declares_entity(self) -> bool:
        names = self.conformance_names()
        return bool(names & {"AppEntity", "TransientAppEntity"}) or self.has(
            r"@AppEntity\s*\("
        )

    def intent_type_names(self) -> set[str]:
        out = set()
        for d in self.decls:
            if d.kind == "extension":
                continue
            if any(c.endswith("Intent") for c in d.conformances):
                out.add(d.name)
        # schema-macro intents: @AppIntent(schema:) struct Foo { }
        for m in re.finditer(
            r"@AppIntent\s*\([^)]*\)\s*(?:public\s+)?struct\s+(\w+)", self.code
        ):
            out.add(m.group(1))
        return out

    def type_body(self, name: str) -> str:
        """The braced bodies of `name`'s declaration and of its extensions in this file.

        Several intents often share one file; a file-wide search would give every one of
        them the confirmation prompt or the `isDiscoverable = false` of a neighbour.
        """
        heads = [d.line for d in self.decls if d.name == name]
        for m in re.finditer(r"@AppIntent\s*\([^)]*\)\s*(?:public\s+)?struct\s+(\w+)", self.code):
            if m.group(1) == name:
                heads.append(self.code[: m.end()].count("\n") + 1)
        if not heads:
            return self.code
        offsets = [0]
        for ln in self.code_lines:
            offsets.append(offsets[-1] + len(ln) + 1)
        bodies = []
        for line in sorted(set(heads)):
            i = self.code.find("{", offsets[line - 1])
            if i < 0:
                continue
            depth = 0
            for j in range(i, len(self.code)):
                c = self.code[j]
                if c == "{":
                    depth += 1
                elif c == "}":
                    depth -= 1
                    if depth == 0:
                        break
            bodies.append(self.code[offsets[line - 1] : j + 1])
        return "\n".join(bodies) or self.code


def blank_noncode(text: str) -> str:
    """Blank out comments and string-literal contents, preserving line structure.

    Rules that match on identifiers must not fire on prose in a doc comment or on
    a log message that happens to mention `perform()`.
    """
    out: list[str] = []
    i, n = 0, len(text)
    in_line_comment = False
    block_depth = 0
    in_string = False
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if ch == "\n":
            in_line_comment = False
            in_string = False
            out.append(ch)
            i += 1
            continue
        if in_line_comment:
            out.append(" ")
            i += 1
            continue
        if block_depth:
            if ch == "*" and nxt == "/":
                block_depth -= 1
                out.append("  ")
                i += 2
                continue
            if ch == "/" and nxt == "*":
                block_depth += 1
                out.append("  ")
                i += 2
                continue
            out.append(" ")
            i += 1
            continue
        if in_string:
            if ch == "\\" and nxt:
                out.append("  ")
                i += 2
                continue
            if ch == '"':
                in_string = False
                out.append('"')
                i += 1
                continue
            out.append(" ")
            i += 1
            continue
        if ch == "/" and nxt == "/":
            in_line_comment = True
            out.append("  ")
            i += 2
            continue
        if ch == "/" and nxt == "*":
            block_depth = 1
            out.append("  ")
            i += 2
            continue
        if ch == '"':
            in_string = True
            out.append('"')
            i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


DECL_RE = re.compile(
    r"^\s*(?:(?:public|package|internal|private|fileprivate|final|open|indirect|nonisolated)\s+)*"
    r"(struct|class|enum|actor|extension)\s+([A-Z]\w*)\s*(?::\s*([^{]+?))?\s*\{",
)


def parse_conformances(raw: str | None) -> list[str]:
    if not raw:
        return []
    raw = re.sub(r"where\b.*$", "", raw)
    parts = []
    depth = 0
    current = ""
    for ch in raw:
        if ch in "<([":
            depth += 1
        elif ch in ">)]":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(current)
            current = ""
        else:
            current += ch
    parts.append(current)
    out = []
    for p in parts:
        p = p.strip()
        p = re.sub(r"^any\s+", "", p)
        p = re.sub(r"<.*>$", "", p).strip()
        if p:
            out.append(p)
    return out


@functools.lru_cache(maxsize=None)
def nearest_project(root: str, dirpath: str) -> str | None:
    """Closest directory from dirpath up to root that holds an .xcodeproj."""
    root = os.path.abspath(root)
    d = os.path.abspath(dirpath)
    while True:
        try:
            if any(n.endswith(".xcodeproj") for n in os.listdir(d)):
                return d
        except OSError:
            pass
        if d == root or os.path.dirname(d) == d:
            return None
        d = os.path.dirname(d)


def in_swift_package(root: str, dirpath: str) -> bool:
    """True when a Package.swift sits in dirpath or an ancestor up to root.

    A folder named Sources is not enough: app targets often keep their code in
    App/Sources/, and treating that as a package flags the AppShortcutsProvider
    that is correctly placed in the app target.
    """
    root = os.path.abspath(root)
    d = os.path.abspath(dirpath)
    while True:
        if os.path.isfile(os.path.join(d, "Package.swift")):
            return True
        if d == root:
            return False
        parent = os.path.dirname(d)
        if parent == d:
            return False
        d = parent


def load_files(root: str) -> list[SwiftFile]:
    files: list[SwiftFile] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS and not d.endswith(".xcodeproj")]
        for fn in filenames:
            if not fn.endswith(".swift"):
                continue
            abspath = os.path.join(dirpath, fn)
            rel = os.path.relpath(abspath, root)
            try:
                text = open(abspath, encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            parts = rel.split(os.sep)
            module = None
            if "Sources" in parts:
                i = parts.index("Sources")
                if i + 1 < len(parts) - 1:
                    module = parts[i + 1]
            is_test = (
                fn.endswith("Tests.swift")
                or fn.endswith("Test.swift")
                or any(p.endswith(("Tests", "Test", "UITest", "UITests")) for p in parts[:-1])
            )
            code = blank_noncode(text)
            sf = SwiftFile(
                path=rel,
                abspath=abspath,
                text=text,
                lines=text.splitlines(),
                code=code,
                code_lines=code.splitlines(),
                target=parts[0],
                module=module,
                is_test=is_test,
                is_package=in_swift_package(root, dirpath),
                project=nearest_project(root, dirpath),
            )
            for i, ln in enumerate(sf.code_lines):
                m = DECL_RE.match(ln)
                if m:
                    sf.decls.append(
                        Decl(
                            name=m.group(2),
                            kind=m.group(1),
                            conformances=parse_conformances(m.group(3)),
                            line=i + 1,
                        )
                    )
            files.append(sf)
    return files


# ---------------------------------------------------------------------------
# rules
# ---------------------------------------------------------------------------

RULES: dict[str, str] = {}
_RULE_FUNCS: list[tuple[str, object]] = []


def rule(name: str, doc: str):
    def deco(fn):
        RULES[name] = doc
        _RULE_FUNCS.append((name, fn))
        return fn

    return deco




def body_lines(f: SwiftFile, header: re.Pattern[str]) -> Iterable[tuple[int, str]]:
    """Yield (0-based index, code line) for lines inside every body whose declaration
    line matches `header`. Brace-counted, so a nested closure on the closing line is
    still reported before the body is considered finished."""
    depth: int | None = None
    for i, ln in enumerate(f.code_lines):
        if depth is None:
            if header.search(ln):
                depth = ln.count("{") - ln.count("}")
                if depth <= 0:
                    depth = None if "}" in ln else 0
            continue
        yield i, ln
        depth += ln.count("{") - ln.count("}")
        if depth <= 0:
            depth = None


@rule("shortcuts-provider-placement", "AppShortcutsProvider must live in the app target, never in a package")
def r_shortcuts_placement(files: list[SwiftFile]) -> Iterable[Finding]:
    providers = [
        (f, d) for f in files for d in f.decls if "AppShortcutsProvider" in d.conformances
    ]
    for f, d in providers:
        if f.is_package:
            yield Finding(
                "shortcuts-provider-placement", "error", f.path, d.line,
                f"{d.name} conforms to AppShortcutsProvider inside a Swift package.",
                "autoShortcuts is NOT aggregated from packages into the app's unified "
                "Metadata.appintents — App Shortcuts silently never register. Move the "
                f"provider to the app target and `import` the intents. See app-intents-execution-and-processes/references/packaging.md",
            )
    # A repository can hold several apps, one .xcodeproj each; the limit is per app.
    by_project: dict[str | None, list[tuple[SwiftFile, Decl]]] = {}
    for f, d in providers:
        by_project.setdefault(f.project, []).append((f, d))
    for group in by_project.values():
        if len(group) > 1:
            f, d = group[1]
            yield Finding(
                "shortcuts-provider-placement", "error", f.path, d.line,
                f"{len(group)} AppShortcutsProvider declarations found in one project "
                f"({', '.join(p[1].name for p in group)}).",
                "An app supports exactly one AppShortcutsProvider; more than one is a build error. "
                "If they belong to different app targets of one project, this is a false positive.",
            )
    for f, _ in providers:
        count = len(re.findall(r"\bAppShortcut\s*\(", f.code))
        if count > 10:
            yield Finding(
                "shortcuts-provider-placement", "error", f.path, 1,
                f"{count} AppShortcut entries declared (Apple's limit is 10).",
                "Collapse variants into one AppShortcut with an AppEnum/AppEntity parameter "
                f"and several phrases. See app-intents-system-surfaces/SKILL.md",
            )


def package_is_dynamic(root: str, f: SwiftFile) -> bool:
    """True when the manifest that owns `f` declares a dynamic library product."""
    root, d = os.path.abspath(root), os.path.dirname(os.path.abspath(f.abspath))
    while True:
        manifest = os.path.join(d, "Package.swift")
        if os.path.isfile(manifest):
            text = open(manifest, encoding="utf-8", errors="replace").read()
            return re.search(r"type\s*:\s*\.dynamic\b", blank_noncode(text)) is not None
        if d == root or os.path.dirname(d) == d:
            return False
        d = os.path.dirname(d)


@rule("app-intents-package-static-link", "includedPackages is for dynamically linked code — a static package needs no AppIntentsPackage")
def r_package_static_link(files: list[SwiftFile]) -> Iterable[Finding]:
    static_packages: set[str] = set()
    dynamic_packages: set[str] = set()
    for f in files:
        if not f.is_package or f.is_test:
            continue
        for d in f.decls:
            if "AppIntentsPackage" in d.conformances:
                (dynamic_packages if package_is_dynamic(os.sep, f) else static_packages).add(d.name)
    static_packages -= dynamic_packages  # one name in both kinds of package: cannot tell which is meant
    if not static_packages:
        return
    for f in files:
        if f.is_test:
            continue
        for line, _ in f.find(r"\bincludedPackages\b"):
            block = "\n".join(f.code_lines[line - 1 : line + 8])
            named = sorted(n for n in static_packages if re.search(rf"\b{n}\.self\b", block))
            if not named:
                continue
            yield Finding(
                "app-intents-package-static-link", "warn", f.path, line,
                f"includedPackages names {', '.join(named)}, which is linked statically.",
                "Static linking already merges the package's metadata, so the declaration adds only "
                "extract.packagedata. In a shipped app that file kept every intent out of Shortcuts, Siri "
                "and Spotlight after a TestFlight / App Store install, while installs from Xcode worked. "
                "Remove the declarations unless the package is a dynamic library or framework. "
                "See app-intents-execution-and-processes/references/packaging.md",
            )


@rule("interactive-intent-from-button", "requestConfirmation / requestChoice intents must not be invoked from Button(intent:) or a control")
def r_interactive_from_button(files: list[SwiftFile]) -> Iterable[Finding]:
    interactive: dict[str, str] = {}
    for f in files:
        if not f.declares_intent():
            continue
        for name in f.intent_type_names():
            if re.search(r"\brequest(?:Confirmation|Choice)\s*\(", f.type_body(name)):
                interactive[name] = f.path
    if not interactive:
        return
    call_sites = [
        (r"Button\s*\(\s*(?:role\s*:[^,]+,\s*)?intent\s*:\s*{name}\s*\(", "Button(intent:)"),
        (r"ControlWidgetButton\s*\(\s*action\s*:\s*{name}\s*\(", "ControlWidgetButton(action:)"),
        (r"action\s*:\s*{name}\s*\(", "a widget/control action:"),
    ]
    for f in files:
        if f.is_test:
            continue
        for name, decl_path in interactive.items():
            if name not in f.code:
                continue
            for tmpl, label in call_sites:
                rx = re.compile(tmpl.format(name=re.escape(name)))
                for i, ln in enumerate(f.lines):
                    if rx.search(ln):
                        yield Finding(
                            "interactive-intent-from-button", "error", f.path, i + 1,
                            f"{name} uses requestConfirmation/requestChoice ({decl_path}) "
                            f"but is invoked from {label}.",
                            "There is no surface to answer on: the run fails with "
                            "LNPerformActionErrorCodeUnsupportedValueType and NOTHING happens — no error UI. "
                            "Confirm in SwiftUI (.confirmationDialog) and call a non-interactive twin intent. "
                            f"See app-intents-parameters-and-prompts/references/asking-and-updating.md",
                        )
                        break


@rule("manual-perform", "Never call intent.perform() directly — @Dependency is only resolved on system dispatch")
def r_manual_perform(files: list[SwiftFile]) -> Iterable[Finding]:
    # `SomeIntent(...).perform()` or `someIntent.perform()` — an intent-shaped receiver.
    rx = re.compile(
        r"(?:\b\w*[Ii]ntent\w*\s*\([^()]*\)|\b\w*[Ii]ntent\w*)\s*\.perform\s*\(\s*\)"
    )
    for f in files:
        for i, ln in enumerate(f.code_lines):
            if "func perform(" in ln or "performBackgroundTask" in ln:
                continue
            m = rx.search(ln)
            if not m:
                continue
            yield Finding(
                "manual-perform", "error", f.path, i + 1,
                f"Direct `perform()` call: {m.group(0).strip()}",
                "@Dependency is injected by the system when it dispatches the intent; a manual call "
                "leaves it zero-initialised and traps at first use. Use Button(intent:) from UI, or "
                f"AppIntentsTesting's `run()` from tests. See app-intents-ui-and-feedback/references/ui-integration.md",
            )


@rule("button-role-order", "Button(role:intent:) — role comes first")
def r_button_role_order(files: list[SwiftFile]) -> Iterable[Finding]:
    rx = re.compile(r"Button\s*\(\s*intent\s*:[^)]*\brole\s*:")
    for f in files:
        for i, ln in enumerate(f.lines):
            if rx.search(ln):
                yield Finding(
                    "button-role-order", "error", f.path, i + 1,
                    "Button(intent:…, role:…) resolves to a different init.",
                    "Write `Button(role: .destructive, intent: …)`; the reversed order fails with "
                    f"\"extraneous argument label 'intent:'\". See app-intents-ui-and-feedback/references/ui-integration.md",
                )


@rule("widget-reload-coverage", "A data mutation must reload timelines AND controls")
def r_widget_reload(files: list[SwiftFile]) -> Iterable[Finding]:
    timeline_files = [f for f in files if f.has(r"reloadAllTimelines\s*\(")]
    # Without a control there is nothing for reloadAllControls() to refresh.
    has_controls = any(
        f.has(r"\bControlWidget(?:Button|Toggle)?\b|\bStaticControlConfiguration\s*\(|\bAppIntentControlConfiguration\s*\(")
        for f in files
    )
    for f in timeline_files:
        if not has_controls or f.has(r"reloadAllControls\s*\("):
            continue
        line = f.find(r"reloadAllTimelines\s*\(")[0][0]
        yield Finding(
            "widget-reload-coverage", "warn", f.path, line,
            "reloadAllTimelines() without ControlCenter.shared.reloadAllControls().",
            "Home widgets and Control Center are separate APIs. The system only auto-reloads the ONE "
            "control that ran the intent; every other control keeps showing stale values. "
            f"See app-intents-centric-design/references/service-and-side-effects.md",
        )
    if len(timeline_files) > 1:
        for f in timeline_files[1:]:
            yield Finding(
                "widget-reload-coverage", "warn", f.path, f.find(r"reloadAllTimelines\s*\(")[0][0],
                f"reloadAllTimelines() is called from {len(timeline_files)} files.",
                "Funnel surface refresh through one helper called from the Service's `defer`, so no "
                "intent can forget it.",
            )


@rule("control-feedback", "Controls show neither dialog nor snippet — don't return them, notify only on failure")
def r_control_feedback(files: list[SwiftFile]) -> Iterable[Finding]:
    control_intents: set[str] = set()
    for f in files:
        for m in re.finditer(
            r"ControlWidget(?:Button|Toggle)\s*\((?:[^()]|\([^()]*\))*?action\s*:\s*(\w+)\s*[.(]",
            f.code,
            re.S,
        ):
            control_intents.add(m.group(1))
    if not control_intents:
        return
    for f in files:
        names = f.intent_type_names() & control_intents
        if not names:
            continue
        for pattern, what in (
            (r"\bdialog\s*:", "a dialog"),
            (r"\bsnippetIntent\s*:", "a snippet"),
        ):
            for line, _ in f.find(pattern):
                yield Finding(
                    "control-feedback", "warn", f.path, line,
                    f"{'/'.join(sorted(names))} is wired to a Control but returns {what}.",
                    "Verified on device (dialog 2026-04-14, snippet 2026-08-12): Control Center presents "
                    "neither. Feedback = the control's own redraw after perform() returns; add a local "
                    f"notification for FAILURES only. See app-intents-ui-and-feedback/references/feedback-channels.md",
                )


@rule("deprecated-app-intents-api", "Deprecated or renamed App Intents API")
def r_deprecated(files: list[SwiftFile]) -> Iterable[Finding]:
    patterns = [
        (r"\bForegroundContinuableIntent\b",
         "ForegroundContinuableIntent is deprecated.",
         "Use `supportedModes: [.background, .foreground(.dynamic)]` and `continueInForeground()`."),
        (r"\bopenAppWhenRun\b",
         "openAppWhenRun is superseded by supportedModes.",
         "`.background` == false, `.foreground(.immediate)` == true."),
        (r"schema\s*:\s*\.system\.search\b(?!InApp)",
         ".system.search is deprecated.",
         "Use `.system.searchInApp` (wwdc2026-343 14:50)."),
        (r"CLKComplication",
         "ClockKit complications are legacy.",
         "watchOS complications are WidgetKit widgets; reload them with WidgetCenter."),
    ]
    for f in files:
        for pat, msg, hint in patterns:
            for line, _ in f.find(pat):
                yield Finding("deprecated-app-intents-api", "warn", f.path, line, msg, hint)


@rule("canimport-platform-gap", "#if canImport(X) alone does not prove the API is available on that platform")
def r_canimport(files: list[SwiftFile]) -> Iterable[Finding]:
    gapped = {
        "VisualIntelligence": ("!os(visionOS)", "framework imports on visionOS device SDK but the schema is unavailable — simulator builds pass, device builds fail"),
        "_AppIntents_UIKit": ("!os(watchOS)", "framework exists on watchOS but UISceneAppIntent / UIScene do not"),
        "_AppIntents_SwiftUI": ("os(iOS) || os(visionOS)", "framework exists on macOS but onAppIntentExecution is not declared there"),
    }
    for f in files:
        for i, ln in enumerate(f.lines):
            if not ln.lstrip().startswith("#if"):
                continue
            for fw, (fix, why) in gapped.items():
                if f"canImport({fw})" in ln and "os(" not in ln:
                    yield Finding(
                        "canimport-platform-gap", "warn", f.path, i + 1,
                        f"`canImport({fw})` guard has no os() clause.",
                        f"{why}. Add `&& {fix}`. See app-intents-execution-and-processes/references/platform-availability.md",
                    )


@rule("control-widget-visionos-guard", "ControlWidget types do not exist on visionOS")
def r_control_guard(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        # only the declaration / usage sites, not intents that merely mention a control
        declares = any("ControlWidget" in c for d in f.decls for c in d.conformances)
        uses = f.has(r"\bControlWidget(?:Button|Toggle)\s*\(|\bStaticControlConfiguration\s*\(")
        if not (declares or uses):
            continue
        if re.search(r"#if[^\n]*os\(", f.code):
            continue
        line = f.find(r"\bControlWidget|\bStaticControlConfiguration")[0][0]
        yield Finding(
            "control-widget-visionos-guard", "warn", f.path, line,
            "Control Center types used without a platform guard.",
            "Controls ship on iPhone/iPad/Watch/Mac but NOT visionOS. Wrap in `#if !os(visionOS)`; "
            f"`if #available` cannot stop type resolution. See app-intents-execution-and-processes/references/platform-availability.md",
        )


@rule("entity-dependency", "AppEntity cannot use @Dependency")
def r_entity_dependency(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        if not f.declares_entity() or f.declares_intent():
            continue
        # queries may use @Dependency; only flag when the entity type itself does
        for m in re.finditer(r"@AppEntity[^\n]*\n|struct\s+\w+\s*:[^\n]*AppEntity", f.text):
            break
        for line, _ in f.find(r"^\s*@Dependency\b"):
            if any(
                "Query" in d.name and d.line < line for d in f.decls
            ):
                continue
            yield Finding(
                "entity-dependency", "error", f.path, line,
                "@Dependency inside an AppEntity.",
                "Dependency injection is intent-only ('Unknown attribute Dependency' on entities). "
                "Register an ambient @MainActor store (e.g. `EntityStore.register(container:)`) in every "
                f"process and read it from the entity. See app-intents-entities-and-search/references/property-macros.md",
            )


@rule("swiftdata-in-intent", "Persistence belongs in a Service, not in perform()")
def r_swiftdata_in_intent(files: list[SwiftFile]) -> Iterable[Finding]:
    pats = [r"\bModelContext\s*\(", r"\.mainContext\b", r"\bFetchDescriptor<"]
    for f in files:
        if not f.declares_intent() or f.is_test:
            continue
        if "Query" in f.path:
            continue
        for pat in pats:
            hits = f.find(pat)
            if hits:
                yield Finding(
                    "swiftdata-in-intent", "warn", f.path, hits[0][0],
                    f"Intent file touches SwiftData directly ({hits[0][1].strip()[:60]}).",
                    "Intents own parameters + feedback; a @MainActor Service owns persistence, surface "
                    "reload and Spotlight indexing. (Exception: SnippetIntent bodies and AppEntity "
                    "properties cannot use @Dependency — there, read a registered ambient store, and keep "
                    f"the fetch itself in a store/service method.) See app-intents-centric-design/references/service-and-side-effects.md",
                )
                break


@rule("transient-entity-misuse", "TransientAppEntity cannot be indexed or annotated")
def r_transient(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        for d in f.decls:
            if "TransientAppEntity" in d.conformances and "IndexedEntity" in d.conformances:
                yield Finding(
                    "transient-entity-misuse", "error", f.path, d.line,
                    f"{d.name} is both TransientAppEntity and IndexedEntity.",
                    "A transient entity has no query, so Spotlight cannot resolve it back. Persist it as "
                    f"an AppEntity or drop IndexedEntity. See app-intents-entities-and-search/references/entity-shapes-and-scale.md",
                )


@rule("snippet-intent-discoverability", "SnippetIntent should not be discoverable")
def r_snippet(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        for d in f.decls:
            if "SnippetIntent" not in d.conformances:
                continue
            if re.search(r"isDiscoverable\s*(?::\s*Bool\s*)?=\s*false", f.code):
                continue
            yield Finding(
                "snippet-intent-discoverability", "warn", f.path, d.line,
                f"{d.name} is a SnippetIntent without `isDiscoverable = false`.",
                "Snippets are presented via `snippetIntent:`; exposing them in Shortcuts adds an action "
                f"nobody can use meaningfully. See app-intents-ui-and-feedback/references/snippets.md",
            )


@rule("app-enum-display", "Every AppEnum needs caseDisplayRepresentations")
def r_app_enum(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        for d in f.decls:
            if d.kind != "enum" or "AppEnum" not in d.conformances:
                continue
            if "caseDisplayRepresentations" in f.code or "@AppEnum" in f.code:
                continue
            yield Finding(
                "app-enum-display", "warn", f.path, d.line,
                f"{d.name}: AppEnum without caseDisplayRepresentations.",
                "A missing case is a runtime fatalError, not a compile error. Also: raw values are "
                f"persisted by string — never renumber or rename them. See app-intents-entities-and-search/references/entity-surface.md",
            )


@rule("conditional-assert", "Tests must not hide failures behind `if …waitForExistence`")
def r_conditional_assert(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        if not f.is_test:
            continue
        for i, ln in enumerate(f.code_lines):
            s = ln.strip()
            m = re.match(r"(?:\}\s*else\s+)?if\b.*?\b(waitForExistence|exists)\b", s)
            if not m:
                continue
            if re.match(r"(?:\}\s*else\s+)?if\s*![^&|,]*\b(?:waitForExistence\s*\([^)]*\)|exists)\s*\{", s):
                continue  # `if !x.exists { recover }` acts on absence; it hides no assertion
            window = "\n".join(f.code_lines[i : i + 8])
            if "XCTFail" in window:
                continue  # the else-branch fails explicitly: that is a real assertion
            # `if x.waitForExistence(...)` means you EXPECTED it — branching on it hides failure.
            waited = m.group(1) == "waitForExistence"
            yield Finding(
                "conditional-assert", "error" if waited else "warn", f.path, i + 1,
                f"Conditional assertion: {f.lines[i].strip()[:80]}",
                "If the element never appears the body never runs and the test goes green. This shape "
                "hid a completely broken delete path for months. Assert first "
                f"(`XCTAssertTrue(el.waitForExistence(timeout:))`), then act. See app-intents-testing/references/tests-that-lie.md",
            )


@rule("live-activity-intent-conformance", "Intents that touch Activity state should be LiveActivityIntent")
def r_live_activity(files: list[SwiftFile]) -> Iterable[Finding]:
    for f in files:
        if not f.declares_intent():
            continue
        if not f.has(r"\bactivity\.(?:end|update)\s*\(|Activity<[^>]+>\.(?:activities|request)"):
            continue
        if "LiveActivityIntent" in f.code:
            continue
        line = f.find(r"\bactivity\.(?:end|update)\s*\(|Activity<")[0][0]
        yield Finding(
            "live-activity-intent-conformance", "warn", f.path, line,
            "Intent mutates Live Activity state without LiveActivityIntent conformance.",
            "LiveActivityIntent is what Apple documents as running perform() in the app's process (and it "
            "is the only way to START an activity from the background). Conform under `#if os(iOS)`. "
            f"See app-intents-execution-and-processes/references/dependencies-and-registration.md",
        )


@rule("entity-no-properties", "An AppEntity with no @Property members is invisible to Shortcuts, Siri and Spotlight")
def r_entity_no_properties(files: list[SwiftFile]) -> Iterable[Finding]:
    prop_rx = r"@(?:Property|ComputedProperty|DeferredProperty)\b"
    for f in files:
        if f.is_test:
            continue
        # Schema macros infer @Property for the members the schema defines.
        if f.has(r"@AppEntity\s*\("):
            continue
        if f.has(prop_rx):
            continue
        for d in f.decls:
            if d.kind == "extension":
                continue
            if not ({"AppEntity", "TransientAppEntity"} & set(d.conformances)):
                continue
            yield Finding(
                "entity-no-properties", "warn", f.path, d.line,
                f"{d.name} exposes no @Property members.",
                "Only @Property members reach the system: without them the entity cannot be "
                "filtered in Shortcuts, read by Siri or indexed in Spotlight — it is a display-only "
                "shell. Fine on purpose for a pure picker value; otherwise annotate the members the "
                f"system should see. See app-intents-entities-and-search/references/entity-surface.md",
            )


@rule("query-no-suggestions", "An EntityQuery with no suggestedEntities() leaves parameter pickers empty")
def r_query_no_suggestions(files: list[SwiftFile]) -> Iterable[Finding]:
    # Enumerable / property queries derive suggestions from their own required members.
    exempt = {"EnumerableEntityQuery", "EntityPropertyQuery"}
    candidates: dict[str, tuple[SwiftFile, Decl]] = {}
    for f in files:
        if f.is_test:
            continue
        for d in f.decls:
            names = set(d.conformances)
            if not (names & {"EntityQuery", "EntityStringQuery", "IndexedEntityQuery"}):
                continue
            if names & exempt:
                continue
            if d.kind == "extension":
                continue
            candidates.setdefault(d.name, (f, d))
    for name, (f, d) in candidates.items():
        # A conformance or the implementation may live in another file: look project-wide.
        mentions = [g for g in files if name in g.code]
        if any(g.has(r"\b(?:suggestedEntities|allEntities)\s*\(") for g in mentions):
            continue
        if any(set(g.conformance_names()) & exempt for g in mentions if name in g.code):
            continue
        yield Finding(
            "query-no-suggestions", "warn", f.path, d.line,
            f"{name} implements no suggestedEntities().",
            "suggestedEntities() is what fills the parameter picker in Shortcuts and Siri. "
            "Returning the empty default means people see a blank list and assume the app is "
            f"broken. If it is cheap to compute, implement it. See app-intents-entities-and-search/references/entity-surface.md",
        )


@rule("value-query-needs-open-intent", "Every entity a Visual Intelligence value query returns must be openable")
def r_value_query_open_intent(files: list[SwiftFile]) -> Iterable[Finding]:
    queries = [
        (f, d) for f in files if not f.is_test
        for d in f.decls if "IntentValueQuery" in d.conformances
    ]
    if not queries:
        return
    has_open = any("OpenIntent" in f.conformance_names() for f in files)
    if has_open:
        return
    f, d = queries[0]
    yield Finding(
        "value-query-needs-open-intent", "warn", f.path, d.line,
        f"{d.name} is an IntentValueQuery but the project declares no OpenIntent.",
        "Apple: \"This OpenIntent must exist, otherwise your app won't show up\" "
        "(wwdc2025-275 9:19). The requirement is enforced at compile time only on the macOS "
        f"destination, so an iOS-only build never tells you. See app-intents-system-surfaces/references/visual-intelligence-and-onscreen.md",
    )


@rule("donate-inside-perform", "Donate from the app's UI, never from perform() — it cannot tell callers apart")
def r_donate_inside_perform(files: list[SwiftFile]) -> Iterable[Finding]:
    rx = re.compile(r"\bdonate\s*\(|IntentDonationManager\.shared\.donate\b")
    header = re.compile(r"\bfunc\s+perform\s*\(")
    for f in files:
        if f.is_test:
            continue
        for i, ln in body_lines(f, header):
            m = rx.search(ln)
            if m and "deleteDonations" not in ln:
                yield Finding(
                    "donate-inside-perform", "warn", f.path, i + 1,
                    f"Donation issued inside perform(): {m.group(0).strip()}",
                    'Apple: "Restrict your donations to direct interactions with your app\'s '
                    'interface, and not to interactions started by Siri or the Shortcuts app." '
                    "perform() cannot tell who called it (systemContext exposes only currentMode "
                    "and isVoiceOnly), so this also donates the Siri/Shortcuts runs. Donate at the "
                    f"UI site, or use callAsFunction(donate:). See app-intents-centric-design/references/service-and-side-effects.md",
                )


@rule("localized-string-literal", "Runtime values go into LocalizedStringResource by interpolation, not stringLiteral:")
def r_localized_string_literal(files: list[SwiftFile]) -> Iterable[Finding]:
    # A literal argument is fine ("Done"); a variable/expression is the bug.
    rx = re.compile(r"LocalizedStringResource\s*\(\s*stringLiteral\s*:\s*([^)]+)\)")
    for f in files:
        for i, ln in enumerate(f.code_lines):
            m = rx.search(ln)
            if not m:
                continue
            arg = m.group(1).strip()
            if arg.startswith('"') and arg.endswith('"'):
                continue
            yield Finding(
                "localized-string-literal", "warn", f.path, i + 1,
                f"LocalizedStringResource(stringLiteral: {arg}) uses a runtime value as a "
                "localization key.",
                "Every render becomes a lookup for a key no catalogue contains, and the string is "
                f'never extracted for translation. Write `"\\({arg})"` instead. '
                f"See app-intents-entities-and-search/references/entity-surface.md",
            )


@rule("spotlight-attribute-collision", "attributeSet must not write a CSSearchableItemAttributeSet key that @Property(indexingKey:) also maps")
def r_spotlight_attribute_collision(files: list[SwiftFile]) -> Iterable[Finding]:
    key_rx = re.compile(r"indexingKey\s*:\s*\\\.(\w+)")
    assign_rx = re.compile(r"\b\w+\s*\.\s*(\w+)\s*=")
    for f in files:
        if f.is_test:
            continue
        mapped = {m.group(1) for m in key_rx.finditer(f.code)}
        if not mapped:
            continue
        # Only look inside an attributeSet body.
        for i, ln in body_lines(f, re.compile(r"\bvar\s+attributeSet\b")):
            m = assign_rx.search(ln)
            if m and m.group(1) in mapped:
                key = m.group(1)
                yield Finding(
                    "spotlight-attribute-collision", "warn", f.path, i + 1,
                    f"attributeSet writes `.{key}`, which a @Property(indexingKey: \\.{key}) "
                    "already maps.",
                    "Which side wins on a shared key is undocumented, so the value you meant to "
                    "put into the semantic index can be silently replaced. Keep attributeSet to "
                    "keys no indexingKey claims (dueDate, keywords, displayName) and express "
                    f"status as keywords. See app-intents-entities-and-search/references/spotlight.md",
                )


@rule("locale-insensitive-entity-match", "entities(matching:) compares user input — use localizedStandardContains")
def r_locale_insensitive_entity_match(files: list[SwiftFile]) -> Iterable[Finding]:
    rx = re.compile(r"\.lowercased\s*\(\s*\)|\.uppercased\s*\(\s*\)")
    for f in files:
        if f.is_test:
            continue
        # `entities(matching string: String)` — the argument label is `matching`,
        # the parameter name is arbitrary, so stop at the label.
        header = re.compile(r"\bfunc\s+entities\s*\(\s*matching\b")
        for i, ln in body_lines(f, header):
            if rx.search(ln) and "contains" in ln.lower():
                yield Finding(
                    "locale-insensitive-entity-match", "warn", f.path, i + 1,
                    "entities(matching:) folds case by hand before comparing.",
                    "The input is what a person said or typed. lowercased().contains() is "
                    "locale-independent and treats kana/katakana, diacritics and Turkish dotless I "
                    "as different characters. Use localizedStandardContains(_:). "
                    f"See app-intents-entities-and-search/references/entity-surface.md",
                )


# ---------------------------------------------------------------------------
# surface coverage
# ---------------------------------------------------------------------------

# (label, detection pattern, what adopting it would take, reference)
SURFACES: list[tuple[str, str, str, str]] = [
    ("Shortcuts actions", r":\s*(?:[\w\s,]*\b)?AppIntent\b|@AppIntent\s*\(",
     "any discoverable AppIntent is already a Shortcuts action", "levels"),
    ("Siri phrases", r"\bAppShortcutsProvider\b",
     "AppShortcutsProvider in the APP target, <=10 entries", "packaging"),
    ("App UI via intents", r"Button\s*\(\s*(?:role\s*:[^,]+,\s*)?intent\s*:",
     "replace view-model calls with Button(intent:)", "ui"),
    ("Widget", r"\bTimelineProvider\b|\bAppIntentTimelineProvider\b|:\s*Widget\b",
     "a widget extension + Button(intent:)/Link", "surfaces"),
    ("Control Center / Action button", r"\bControlWidget\b",
     "ControlWidgetButton, or ControlWidgetToggle + SetValueIntent over a FIXED target", "controls"),
    ("Live Activity", r"\bLiveActivityIntent\b|\bActivityConfiguration\b",
     "ActivityKit + LiveActivityIntent under #if os(iOS)", "surfaces"),
    ("Spotlight index", r"\bIndexedEntity\b",
     "IndexedEntity + index incrementally on mutation", "spotlight"),
    ("Semantic Spotlight", r"indexingKey\s*:",
     "@Property(title:indexingKey:) on iOS/macOS", "spotlight"),
    ("Interactive snippets", r"\bSnippetIntent\b",
     "SnippetIntent returning SwiftUI, attached via snippetIntent:", "snippets"),
    ("Onscreen entities", r"\bappEntityIdentifier\b",
     "userActivity + appEntityIdentifier, or .appEntityIdentifier(forSelectionType:)", "onscreen"),
    ("Visual Intelligence", r"\bIntentValueQuery\b",
     "one IntentValueQuery over SemanticContentDescriptor; entities must be openable", "onscreen"),
    ("Siri tools (27.3+, Developer Preview)", r"\bToolIntent\b|@AppIntent\s*\(\s*\.tool\b",
     "ToolIntent on actions no primary-domain schema covers", "siritools"),
    ("Entity cards in Siri (27.3+)", r"\bSnippetRepresentableEntity\b",
     "SnippetRepresentableEntity returning a CardSnippet", "snippets"),
    ("Schema domain", r"@App(?:Intent|Entity|Enum)\s*\((?:\s*\.\w+\s*,)?\s*schema\s*:",
     "adopt a domain that GENUINELY matches; check the tier first", "schema"),
    ("Open semantics", r"\bOpenIntent\b",
     "OpenIntent on the main entity - prerequisite for Spotlight/VI results", "catalog"),
    ("Delete semantics", r"\bDeleteIntent\b",
     "DeleteIntent taking an ARRAY of entities", "catalog"),
    ("Absolute setter", r"\bSetValueIntent\b",
     "needed by ControlWidgetToggle; idempotent by construction", "sideeffects"),
    ("In-app search from Siri", r"\bShowInAppSearchResultsIntent\b|\.system\.searchInApp",
     "the cheapest schema for an app that fits no domain", "schema"),
    ("Find X where", r"\bEntityPropertyQuery\b",
     "EntityPropertyQuery with properties/sortingOptions/comparators", "entities"),
    ("Proactive prediction", r"\bPredictableIntent\b",
     "PredictableIntent + IntentPrediction descriptions", "catalog"),
    ("Undo", r"\bUndoableIntent\b",
     "UndoableIntent + register actions with the supplied undoManager", "sideeffects"),
    ("Focus filters", r"\bSetFocusFilterIntent\b",
     "SetFocusFilterIntent, if per-Focus behaviour is meaningful", "catalog"),
    ("Media / camera semantics", r"\bAudio(?:Playback|Recording|Starting)Intent\b|\bCameraCaptureIntent\b|\bPlayVideoIntent\b",
     "a conformance on an intent you already have", "catalog"),
    ("Bulk / long-running", r"\bEntityCollection<|\bLongRunningIntent\b",
     "EntityCollection + LongRunningIntent + CancellableIntent", "shapes"),
    ("Cross-device entities", r"\bSyncableEntity\b",
     "free if id is already stable across devices", "shapes"),
    ("Export to other apps", r"\btransferRepresentation\b",
     "Transferable + IntentValueRepresentation", "shapes"),
    ("Retirement path", r"\bDeprecatedAppIntent\b",
     "DeprecatedAppIntent + ReplacementIntent, before deleting an intent type", "catalog"),
    ("Intent tests", r"\bIntentDefinitions\s*\(", "AppIntentsTesting in a UI TEST bundle", "testing"),
]

REF_FILES = {
    "levels":      "app-intents-centric-design/references/adoption-levels.md",
    "sideeffects": "app-intents-centric-design/references/service-and-side-effects.md",
    "surfaces":    "app-intents-system-surfaces/SKILL.md",
    "catalog":     "app-intents-system-surfaces/references/surface-catalog.md",
    "controls":    "app-intents-system-surfaces/references/controls.md",
    "onscreen":    "app-intents-system-surfaces/references/visual-intelligence-and-onscreen.md",
    "packaging":   "app-intents-execution-and-processes/references/packaging.md",
    "ui":          "app-intents-ui-and-feedback/references/ui-integration.md",
    "siritools":   "app-intents-system-surfaces/references/siri-tools-and-app-skills.md",
    "snippets":    "app-intents-ui-and-feedback/references/snippets.md",
    "entities":    "app-intents-entities-and-search/references/entity-surface.md",
    "spotlight":   "app-intents-entities-and-search/references/spotlight.md",
    "shapes":      "app-intents-entities-and-search/references/entity-shapes-and-scale.md",
    "schema":      "app-intents-entities-and-search/references/schema-domains.md",
    "testing":     "app-intents-testing/SKILL.md",
}


def coverage(root: str) -> list[dict]:
    files = [f for f in load_files(root) if not f.is_test]
    tests = [f for f in load_files(root) if f.is_test]
    out = []
    for label, pattern, hint, ref in SURFACES:
        pool = files + tests if label == "Intent tests" else files
        rx = re.compile(pattern)
        hits = [f.path for f in pool if rx.search(f.code)]
        out.append({
            "surface": label,
            "present": bool(hits),
            "files": sorted(hits)[:3],
            "next_step": hint,
            "reference": REF_FILES[ref],
        })
    return out


def print_coverage(rows: list[dict]) -> None:
    present = [r for r in rows if r["present"]]
    missing = [r for r in rows if not r["present"]]
    print("Surfaces reached (a declaration exists — not proof it works; see "
          f"app-intents-testing/SKILL.md):\n")
    for r in present:
        print(f"  reached  {r['surface']}")
    print("\nNot reached (adopt only what the app's actions actually justify — see "
          f"app-intents-system-surfaces/references/surface-catalog.md):\n")
    for r in missing:
        print(f"  --       {r['surface']}\n             {r['next_step']}  [{r['reference']}]")
    print(f"\n{len(present)}/{len(rows)} surfaces. Coverage is not the goal: every surface can "
          "show stale data,\nand every exposed intent is one a person can build an automation on.")


# ---------------------------------------------------------------------------
# gap analysis
# ---------------------------------------------------------------------------

# Verb prefixes that indicate a state change a person asked for. Read-only verbs
# (fetch, load, find, count) are deliberately absent: they are not actions.
ACTION_VERBS = (
    "add|append|apply|archive|assign|attach|cancel|clear|complete|copy|create|delete|"
    "detach|disable|duplicate|edit|enable|export|favorite|favourite|finish|import|"
    "insert|mark|move|new|pause|pin|postpone|rename|reorder|reset|resume|save|schedule|"
    "send|set|share|skip|snooze|sort|star|start|stop|submit|toggle|unarchive|undo|"
    "unpin|unstar|update|upload"
)
ACTION_FUNC_RE = re.compile(
    rf"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:public\s+|internal\s+|open\s+)?"
    rf"(?:static\s+|final\s+|mutating\s+|nonisolated\s+)*func\s+({ACTION_VERBS})(\w*)\s*[(<]",
    re.IGNORECASE,
)
# `favoriteCount()` starts with an action verb but only reads. Names ending in a
# noun like this are projections, not actions.
READ_ONLY_SUFFIX_RE = re.compile(
    r"(Count|Text|Label|Icon|Color|Description|Predicate|Formatter|Descriptor)$"
)
# Types that own actions on the app side. A View is excluded on purpose: an action
# living in a view body is reported by the ui-button probe instead.
ACTION_OWNER_RE = re.compile(
    r"(Service|Store|Repository|Manager|UseCase|Interactor|ViewModel|Model|Coordinator|Controller)$"
)

# (kind, description, pattern, what to ask about it)
UI_ACTION_PROBES: list[tuple[str, str, str, str]] = [
    ("url-handler", "URL / universal link handling",
     r"\.onOpenURL\s*\(|func\s+application\s*\([^)]*open\s+url|NSUserActivityTypeBrowsingWeb",
     "each branch of the handler is an action candidate; the handler should call the service, never perform()"),
    ("action-bus", "NotificationCenter used as an action bus",
     r"NotificationCenter\.default\.post\s*\(",
     "if a user-visible action travels this bus, an intent should own it instead"),
    ("menu-command", "macOS menu commands",
     r":\s*Commands\b|\bCommandMenu\s*\(|\bCommandGroup\s*\(",
     "menu items are an action catalogue already; wire them with Button(intent:)"),
    ("quick-action", "Home screen quick actions",
     r"UIApplicationShortcutItem|shortcutItems",
     "these predate App Shortcuts and duplicate them; migrate to AppShortcutsProvider"),
    ("scheme-open", "custom URL scheme construction",
     r"URL\s*\(\s*string\s*:\s*\"\w+://",
     "an in-app deep link that Spotlight, Siri and Shortcuts cannot follow; OpenIntent can"),
]

# A Button whose closure only moves the UI around is not a missing intent.
UI_NAVIGATION_RE = re.compile(
    r"dismiss|isPresented|showing|showSheet|present|navigat|path\.|selection|"
    r"selected|focus|editMode|withAnimation\s*\{\s*\}|scrollTo|columnVisibility|"
    r"expand|collaps|sortOrder|searchText|filter\s*=|tab\s*=",
    re.IGNORECASE,
)
BUTTON_RE = re.compile(r"\bButton\s*[({]")


def _action_owner(f: SwiftFile, line: int) -> str | None:
    """Name of the innermost action-owning declaration above `line`, if any."""
    owner = None
    for d in f.decls:
        if d.line > line:
            break
        if d.kind == "extension" or ACTION_OWNER_RE.search(d.name):
            owner = d.name
    return owner


def gap(root: str) -> dict:
    """Inventory what the system can already do, and what the app can do that it cannot.

    Grep-level and deliberately over-inclusive on the candidate side: the point is to
    have something to triage in a design session, not to be right on its own.
    """
    files = [f for f in load_files(root) if not f.is_test]

    intents: list[dict] = []
    entities: list[dict] = []
    shortcut_intents: set[str] = set()
    slots: dict[str, int] = {}  # per app (project): the 10-shortcut limit is per app
    for f in files:
        for name in sorted(f.intent_type_names()):
            intents.append({
                "name": name,
                "file": f.path,
                "schema": bool(re.search(rf"@AppIntent\s*\(\s*schema\s*:[^)]*\)\s*(?:public\s+)?struct\s+{name}\b", f.code)),
                "discoverable": not re.search(r"isDiscoverable\s*(?::\s*Bool\s*)?(?:=|\{)\s*false", f.type_body(name)),
            })
        entity_lines = {
            d.name: d.line for d in f.decls
            if d.kind != "extension"
            and ({"AppEntity", "TransientAppEntity"} & set(d.conformances))
        }
        for m in re.finditer(
            r"@AppEntity\s*\([^)]*\)\s*(?:public\s+)?(?:struct|class)\s+(\w+)", f.code
        ):
            entity_lines.setdefault(m.group(1), f.code[: m.start()].count("\n") + 1)
        bounds = sorted(entity_lines.values()) + [len(f.code_lines) + 1]
        for name, start in entity_lines.items():
            stop = next(b for b in bounds if b > start)
            body = "\n".join(f.code_lines[start - 1 : stop - 1])
            entities.append({
                "name": name,
                "file": f.path,
                "properties": len(re.findall(r"@(?:Computed|Deferred)?Property\s*[(<]", body)),
            })
        for m in re.finditer(r"AppShortcut\s*\(\s*intent\s*:\s*(\w+)\s*\(", f.code):
            shortcut_intents.add(m.group(1))
            app = os.path.relpath(f.project, root) if f.project else "."
            slots[app] = slots.get(app, 0) + 1

    intent_files = [f for f in files if f.declares_intent()]
    intent_code = "\n".join(f.code for f in intent_files)

    actions: list[dict] = []
    for f in files:
        if not any(ACTION_OWNER_RE.search(d.name) for d in f.decls):
            continue
        for i, ln in enumerate(f.code_lines):
            m = ACTION_FUNC_RE.match(ln)
            if not m:
                continue
            func = (m.group(1) + m.group(2))
            if READ_ONLY_SUFFIX_RE.search(func):
                continue
            reached = re.search(rf"[.\s(]{re.escape(func)}\s*\(", intent_code) is not None
            actions.append({
                "owner": _action_owner(f, i + 1) or f.path,
                "func": func,
                "file": f.path,
                "line": i + 1,
                "reached_by_intent": reached,
            })

    ui: list[dict] = []
    for f in files:
        for kind, label, pattern, ask in UI_ACTION_PROBES:
            for line, raw in f.code_find(pattern):
                ui.append({"kind": kind, "label": label, "file": f.path, "line": line,
                           "snippet": raw.strip()[:100], "ask": ask})
        if not f.has(r":\s*(?:[\w\s,]*\b)?View\b"):
            continue
        for i, ln in enumerate(f.code_lines):
            if not BUTTON_RE.search(ln):
                continue
            window = "\n".join(f.code_lines[i:i + 6])
            if "intent:" in window or UI_NAVIGATION_RE.search(window):
                continue
            ui.append({"kind": "ui-button", "label": "Button that is not wired to an intent",
                       "file": f.path, "line": i + 1, "snippet": f.lines[i].strip()[:100],
                       "ask": "if this performs a real action, it belongs in an intent (rule 1)"})

    return {
        "intents": sorted(intents, key=lambda d: d["name"]),
        "entities": sorted(entities, key=lambda d: d["name"]),
        "app_shortcuts": sorted(shortcut_intents),
        "app_shortcut_slots": slots,
        "actions": sorted(actions, key=lambda d: (d["reached_by_intent"], d["owner"], d["func"])),
        "ui_candidates": sorted(ui, key=lambda d: (d["kind"], d["file"], d["line"])),
    }


GAP_LIST_CAP = 12


def _print_capped(rows: list[str]) -> None:
    for line in rows[:GAP_LIST_CAP]:
        print(line)
    if len(rows) > GAP_LIST_CAP:
        print(f"      … {len(rows) - GAP_LIST_CAP} more (use --json for the full list)")


def print_gap(g: dict) -> None:
    print("What the system can already do:\n")
    if not g["intents"]:
        print("  (no AppIntent found — this is a level-0 start; see "
              "app-intents-centric-design/references/adoption-levels.md)")
    for it in g["intents"]:
        marks = []
        if it["name"] in g["app_shortcuts"]:
            marks.append("App Shortcut")
        if it["schema"]:
            marks.append("schema")
        if not it["discoverable"]:
            marks.append("not discoverable")
        suffix = f"  [{', '.join(marks)}]" if marks else ""
        print(f"  intent   {it['name']}{suffix}")
    for e in g["entities"]:
        prop = f"{e['properties']} @Property" if e["properties"] else "NO @Property — invisible to Shortcuts/Siri"
        print(f"  entity   {e['name']}  [{prop}]")
    slots = g["app_shortcut_slots"] or {".": 0}
    for project, used in sorted(slots.items()):
        where = "" if len(slots) == 1 else f" ({project})"
        print(f"\n  App Shortcut slots used{where}: {used}/10" if project == min(slots) else f"  App Shortcut slots used{where}: {used}/10")

    unreached = [a for a in g["actions"] if not a["reached_by_intent"]]
    reached = [a for a in g["actions"] if a["reached_by_intent"]]
    print("\nActions in the app that no intent reaches (triage: real action, or internal plumbing?):\n")
    if not unreached:
        print("  (none found)")
    _print_capped([f"  gap      {a['owner']}.{a['func']}()\n             {a['file']}:{a['line']}"
                   for a in unreached])

    by_kind: dict[str, list[dict]] = {}
    for row in g["ui_candidates"]:
        by_kind.setdefault(row["kind"], []).append(row)
    if by_kind:
        print("\nOther places actions hide today:\n")
    for kind, rows in by_kind.items():
        print(f"  {kind}  ({len(rows)}) — {rows[0]['label']}\n             {rows[0]['ask']}")
        _print_capped([f"             {r['file']}:{r['line']}  {r['snippet']}" for r in rows])

    print(f"\n{len(reached)} action(s) already reached by an intent, {len(unreached)} not, "
          f"{len(g['ui_candidates'])} other candidate(s).")
    print("This is a list to talk through, not a list of defects: read it with "
          "app-intents-design-session/references/gap-analysis.md.")


def gap_keys(g: dict) -> dict[str, list[str]]:
    """Line-independent keys for every row the triage has to decide on."""
    def numbered(raw: list[str]) -> list[str]:
        # Identical lines in one file (`Button {`) stay distinct, so adding one more is still a new row.
        seen: dict[str, int] = {}
        out = []
        for k in raw:
            seen[k] = seen.get(k, 0) + 1
            out.append(k if seen[k] == 1 else f"{k} ({seen[k]})")
        return sorted(out)

    return {
        "actions": numbered([f"{a['owner']}.{a['func']}" for a in g["actions"] if not a["reached_by_intent"]]),
        "ui": numbered([f"{r['kind']} {r['file']}: {r['snippet']}" for r in g["ui_candidates"]]),
    }


def write_baseline(g: dict, path: str) -> None:
    """Record today's rows. Reasons already in the file are kept; new rows get an empty one to fill in."""
    old: dict = {}
    if os.path.isfile(path):
        old = json.load(open(path, encoding="utf-8"))
    keys = gap_keys(g)
    out = {section: {k: old.get(section, {}).get(k, "") for k in rows} for section, rows in keys.items()}
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(out, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    blank = sum(1 for rows in out.values() for reason in rows.values() if not reason)
    print(f"wrote {path}: {sum(len(r) for r in out.values())} row(s), {blank} without a reason yet.")


def check_baseline(g: dict, path: str) -> int:
    """Fail when a row appears that nobody triaged, or a kept row has no reason."""
    if not os.path.isfile(path):
        print(f"{path} not found. Triage the --gap rows, then create it with --write-baseline.")
        return 1
    base = json.load(open(path, encoding="utf-8"))
    keys = {section: set(rows) for section, rows in gap_keys(g).items()}
    new = [(section, k) for section, rows in keys.items() for k in rows if k not in base.get(section, {})]
    unexplained = [(section, k) for section, rows in base.items() for k, reason in rows.items()
                   if not str(reason or "").strip() and k in keys.get(section, [])]
    stale = [(section, k) for section, rows in base.items() for k in rows if k not in keys.get(section, [])]
    for section, k in new:
        print(f"new      [{section}] {k}")
    for section, k in unexplained:
        print(f"no reason [{section}] {k}")
    for section, k in stale:
        print(f"gone     [{section}] {k}  (remove it with --write-baseline)")
    if new or unexplained:
        print(f"\n{len(new)} new row(s), {len(unexplained)} without a reason. A new row is usually a feature that "
              "skipped the intent set: add the intent, or record why it stays out. "
              "See app-intents-design-session/references/gap-analysis.md")
        return 1
    print(f"gap check: every row is triaged ({sum(len(r) for r in keys.values())}).")
    return 0


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------


def run(root: str, only: set[str], skip: set[str]) -> list[Finding]:
    files = load_files(root)
    findings: list[Finding] = []
    for name, fn in _RULE_FUNCS:
        if only and name not in only:
            continue
        if name in skip:
            continue
        findings.extend(fn(files))
    findings.sort(key=lambda f: (0 if f.severity == "error" else 1, f.rule, f.path, f.line))
    return findings


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("root", nargs="?", default=".", help="repository root (default: .)")
    ap.add_argument("--json", action="store_true", help="machine-readable output")
    ap.add_argument("--only", default="", help="comma-separated rule names to run")
    ap.add_argument("--skip", default="", help="comma-separated rule names to skip")
    ap.add_argument("--list-rules", action="store_true", help="print the rule catalogue and exit")
    ap.add_argument("--coverage", action="store_true",
                    help="report which system surfaces the project reaches, and what the rest would take")
    ap.add_argument("--gap", action="store_true",
                    help="inventory the intents/entities that exist, and the actions in the app that no intent reaches")
    ap.add_argument("--write-baseline", metavar="FILE",
                    help="with --gap: record today's rows (keeps existing reasons) so later runs can --check")
    ap.add_argument("--check", metavar="FILE",
                    help="with --gap: exit 1 when a row is not in FILE or has no reason (run before each PR)")
    ap.add_argument("--fail-on", choices=["error", "warn", "never"], default="error")
    args = ap.parse_args(argv)
    if (args.write_baseline or args.check) and not args.gap:
        ap.error("--write-baseline and --check need --gap")
    if args.write_baseline and args.check:
        ap.error("use --write-baseline or --check, not both")

    if args.list_rules:
        for name, doc in RULES.items():
            print(f"{name}\n    {doc}")
        return 0

    if args.gap:
        g = gap(args.root)
        if args.write_baseline:
            write_baseline(g, args.write_baseline)
            return 0
        if args.check:
            return check_baseline(g, args.check)
        if args.json:
            print(json.dumps({"root": os.path.abspath(args.root), **g}, indent=2))
        else:
            print_gap(g)
        return 0

    if args.coverage:
        rows = coverage(args.root)
        if args.json:
            print(json.dumps({"root": os.path.abspath(args.root), "surfaces": rows}, indent=2))
        else:
            print_coverage(rows)
        return 0

    only = {s for s in args.only.split(",") if s}
    skip = {s for s in args.skip.split(",") if s}
    findings = run(args.root, only, skip)

    if args.json:
        print(json.dumps({"root": os.path.abspath(args.root),
                          "findings": [f.as_dict() for f in findings]}, indent=2))
    else:
        if not findings:
            print("intent audit: no findings.")
        for f in findings:
            mark = "error" if f.severity == "error" else "warn "
            print(f"{mark} {f.path}:{f.line}  [{f.rule}]\n      {f.message}")
            if f.hint:
                print(f"      -> {f.hint}")
        errors = sum(1 for f in findings if f.severity == "error")
        warns = len(findings) - errors
        if findings:
            print(f"\n{errors} error(s), {warns} warning(s) across {len(RULES)} rules.")

    if args.fail_on == "never":
        return 0
    if args.fail_on == "warn" and findings:
        return 1
    if any(f.severity == "error" for f in findings):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
