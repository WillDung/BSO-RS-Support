$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'solutions\CandidateConsole\CustomPageSource'
$manualPath = Join-Path $source 'ManualConfirm.OnSelect.fx'

@'
import sys, yaml
from pathlib import Path

root = Path(sys.argv[1])
app = yaml.safe_load((root / "Src" / "App.pa.yaml").read_text())
screen = yaml.safe_load((root / "Src" / "Screen1.pa.yaml").read_text())["Screens"]["Screen1"]
controls = {name: control for child in screen["Children"] for name, control in child.items()}

# Catch broken property wiring, not a substitute for the Studio Power Fx compiler.
assert len(controls) == len(screen["Children"]), "Duplicate control names"
for name in ("btnInvalidate", "btnLoad", "btnAcceptResponse"):
    assert "OnSelect" in controls[name]["Properties"], name
text = (root / "Src" / "Screen1.pa.yaml").read_text()
import re

def delimiters(formula):
    stack, quoted, i = [], False, 0
    pairs = {")": "(", "]": "[", "}": "{"}
    while i < len(formula):
        c = formula[i]
        if not quoted and formula[i:i+2] == "//":
            end = formula.find("\n", i)
            i = len(formula) if end < 0 else end
            continue
        if c == '"':
            if quoted and formula[i:i+2] == '""':
                i += 2
                continue
            quoted = not quoted
        elif not quoted:
            if c in "([{":
                stack.append(c)
            elif c in ")]}":
                assert stack and stack.pop() == pairs[c], f"Unbalanced {c}"
        i += 1
    assert not quoted and not stack, "Unterminated formula string or delimiter"

def formulas(node):
    if isinstance(node, dict):
        for value in node.values():
            formulas(value)
    elif isinstance(node, list):
        for value in node:
            formulas(value)
    elif isinstance(node, str) and node.startswith("="):
        delimiters(node)

formulas(screen)
formulas(app)
delimiters((root / "ManualConfirm.OnSelect.fx").read_text())

def argument_count(formula, marker):
    start = formula.index(marker) + len(marker)
    depth, quoted, count, i = 1, False, 1, start
    while i < len(formula):
        c = formula[i]
        if c == '"':
            if quoted and formula[i:i+2] == '""':
                i += 2
                continue
            quoted = not quoted
        elif not quoted:
            if c in "([{":
                depth += 1
            elif c in ")]}":
                depth -= 1
                if depth == 0:
                    return count
            elif c == "," and depth == 1:
                count += 1
        i += 1
    raise AssertionError(f"Unclosed call: {marker}")

on_visible = screen["Properties"]["OnVisible"]
assert argument_count(on_visible[on_visible.index("If(SchedulingBindings.contextEnabled,"):], "If(") == 2
assert argument_count(on_visible, "IfError(") == 2
assert argument_count(on_visible[re.search(r"If\(\s*Lower\(Param\(", on_visible).start():], "If(") == 3
assert re.search(r"Set\(varContextReady, true\);\s*Set\(varStatus, \"Select Talent Acquisition", on_visible)
for target in re.findall(r"Select\((\w+)\)", text):
    assert target == "Parent" or target in controls, f"Unresolved Select target: {target}"
for event in ("ddTA", "ddRoom", "ddInterviewMode", "dpInterviewDate"):
    assert "Select(btnInvalidate)" in controls[event]["Properties"]["OnChange"], event
assert "Filter('TA Directories', statecode = 0)" in controls["ddTA"]["Properties"]["Items"]
assert "Filter(Locations, statecode = 0)" in controls["ddRoom"]["Properties"]["Items"]
for gallery, child_name, label_name in (
    ("galAvailableSlots", "rectSlotSelect", "lblSlot"),
    ("galCommonWindows", "rectWindowSelect", "lblWindow"),
):
    control = controls[gallery]
    assert control["Properties"]["TemplateSize"] == "=44"
    assert "Now() >= varExpiresAt" in control["Properties"]["DisplayMode"]
    children = {name: child for item in control["Children"] for name, child in item.items()}
    assert children[child_name]["Control"] == "Rectangle@2.3.0"
    assert children[child_name]["Properties"]["TabIndex"] == "=0"
    assert children[child_name]["Properties"]["OnSelect"] == "=Select(Parent)"
    assert children[child_name]["Properties"]["AccessibleLabel"] == f"={label_name}.Text"
    assert children[label_name]["Properties"]["OnSelect"] == "=Select(Parent)"
mode_change = controls["ddSelectionMode"]["Properties"]["OnChange"]
assert "Set(varWindowStart, Blank())" in mode_change and "Set(varWindowEnd, Blank())" in mode_change
assert "!IsBlank(varWindowStart) && !IsBlank(varWindowEnd)" in controls["btnValidateCustom"]["Properties"]["OnSelect"]
assert "Set(varWindowStart, Blank())" in controls["tmrExpiry"]["Properties"]["OnTimerEnd"]
expiry = controls["tmrExpiry"]["Properties"]["OnTimerEnd"]
slots = controls["galAvailableSlots"]["Properties"]
assert "Set(varCurrentTime, Now())" in expiry
assert "varSelectedStart <= varCurrentTime" in expiry
assert "Clear(colSelectedSlots)" in expiry and "Set(varSelectedStart, Blank())" in expiry
assert "Filter(colSlots, StartAt > varCurrentTime)" in slots["Items"]
assert "Set(varCurrentTime, Now())" in slots["OnSelect"]
assert "clickedSlot.StartAt <= varCurrentTime" in slots["OnSelect"]
windows = controls["galCommonWindows"]["Properties"]
assert "Filter(colWindows, EndAt > varCurrentTime)" in windows["Items"]
assert "ThisItem.EndAt <= Now()" in windows["OnSelect"]
assert "Now() >= varExpiresAt" in windows["OnSelect"]
assert "varWindowEnd <= varCurrentTime" in expiry
assert "Set(varCurrentTime, Now())" in controls["btnAcceptResponse"]["Properties"]["OnSelect"]
assert controls["txtNotes"]["Control"] == "ModernTextInput@1.1.2"
assert controls["txtNotes"]["Properties"]["Default"] == '=""'
invalidate = controls["btnInvalidate"]["Properties"]["OnSelect"]
assert "Set(varRequestId, GUID())" in invalidate
assert "Clear(colSelectedSlots)" in invalidate
load = controls["btnLoad"]["Properties"]["OnSelect"]
assert load.index("!SchedulingBindings.lookupEnabled") < load.index("ATSuggAvailabilityBridge.Run")
assert "sentId = varRequestId" in load
assert 'startUtc: Text(dpInterviewDate.SelectedDate' in load
accept = controls["btnAcceptResponse"]["Properties"]["OnSelect"]
assert 'Text(varResult.correlationId) <> Text(varRequestId)' in accept
assert "IsEmpty(colResponseIssues)" in accept
assert "Index(partition, n.Value).EndAt <> Index(partition, n.Value + 1).StartAt" in accept
assert 'CountIf(colIntervals, State <> "Free" && StartAt < e && EndAt > s)' in accept
assert "Clear(colEvents)" in controls["tmrExpiry"]["Properties"]["OnTimerEnd"]
assert controls["btnConfirm"]["Properties"]["DisplayMode"] == "=DisplayMode.Disabled"
assert controls["btnReturn"]["Properties"]["OnSelect"] == "=Back()"
assert "Environment.os_sr_cact" not in text, "Private action must not be attached"
assert "manualActionEnabled: false" in app["App"]["Properties"]["Formulas"]
assert not re.search(r"roomEmail|taEmail|User\(\)\.Email|Patch\(|Launch\(", text)
print(f"Native page YAML/wiring checks passed: {len(controls)} controls. Studio compilation not performed.")
'@ | python - $source
if ($LASTEXITCODE -ne 0) { throw 'Native page YAML/wiring check failed.' }

$manual = Get-Content -LiteralPath $manualPath -Raw
if ($manual -notmatch 'RecordManualRound1Schedule' -or
    $manual -notmatch 'varReconcileRequired') {
    throw 'Manual binding candidate lost the audited action or uncertainty gate.'
}
if ($manual -match 'MarkRound1Scheduled|Patch\(') { throw 'Unexpected write path.' }
if ($manual -notmatch 'Set\(varDispatched, true\)' -or
    $manual -notmatch 'Refresh\(InterviewSchedules\)' -or
    $manual -notmatch 'StatusHistoryId') { throw 'Manual binding candidate lost reconciliation evidence.' }
Write-Output 'Manual binding candidate remains unattached; direct action availability is NOT verified.'
