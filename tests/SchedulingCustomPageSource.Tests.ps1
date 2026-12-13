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
def flatten(nodes, flat=None):
    flat = {} if flat is None else flat
    for node in nodes:
        for name, control in node.items():
            assert name not in flat, f"Duplicate control name {name}"
            flat[name] = control
            flatten(control.get("Children", []), flat)
    return flat

controls = flatten(screen["Children"])
for removed in ("ddSelectionMode", "btnTabSlots", "btnTabWindow", "galCommonWindows", "rectWindowSelect", "lblWindow"):
    assert removed not in controls, f"V2.1 removed control still present: {removed}"
for required in ("btnClearSel", "btnSyncManual", "tmrManual", "txtCustomStart", "txtCustomEnd"):
    assert required in controls, required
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
for gallery, child_name, label_name, size in (
    ("galAvailableSlots", "rectSlotSelect", "lblSlot", "=28"),
):
    control = controls[gallery]
    assert control["Properties"]["TemplateSize"] == size
    assert "Now() >= varExpiresAt" in control["Properties"]["DisplayMode"]
    children = {name: child for item in control["Children"] for name, child in item.items()}
    assert children[child_name]["Control"] == "Rectangle@2.3.0"
    assert children[child_name]["Properties"]["TabIndex"] == "=0"
    assert children[child_name]["Properties"]["OnSelect"] == "=Select(Parent)"
    assert children[child_name]["Properties"]["AccessibleLabel"].startswith(f"={label_name}.Text")
    assert children[label_name]["Properties"]["OnSelect"] == "=Select(Parent)"
gallery_props = controls["galAvailableSlots"]["Properties"]
assert gallery_props["ShowScrollbar"] == "=false"
assert gallery_props["WrapCount"].startswith("=If(Parent.Width >= 900, 6, If(Parent.Width >= 560, 5,")
assert "(Len(txtCustomStart.Text) + Len(txtCustomEnd.Text)) > 0" in gallery_props["DisplayMode"]
sync = controls["btnSyncManual"]["Properties"]["OnSelect"]
assert "Clear(colSelectedSlots)" in sync and "Set(varSelectedStart, Blank())" in sync
assert "Select(btnValidateCustom)" in sync and "Len(txtCustomStart.Text) > 0 && Len(txtCustomEnd.Text) > 0" in sync
assert controls["tmrManual"]["Properties"]["OnTimerEnd"] == "=Select(btnSyncManual)"
clear = controls["btnClearSel"]["Properties"]["OnSelect"]
assert "Reset(txtCustomStart)" in clear and "Reset(txtCustomEnd)" in clear and "Clear(colSelectedSlots)" in clear
for name in ("txtCustomStart", "txtCustomEnd"):
    assert controls[name]["Properties"]["OnChange"] == "=Select(btnSyncManual)", name
for name in ("imgTimelineBase", "imgTimelineSel", "imgLegend"):
    assert controls[name]["Control"].startswith("Image@"), name
    assert controls[name]["Properties"]["AccessibleLabel"], name
base_image = controls["imgTimelineBase"]["Properties"]["Image"]
assert "colIntervals" in base_image and "colWindows" in base_image and "DateDiff(t0, StartAt, TimeUnit.Seconds)" in base_image
assert '"[$-en-US]0.00"' in base_image and "0.##" not in base_image, "SVG numbers must not end with a bare dot"
for hexcolor in ("#D1EDDB", "#EDC7C7", "#E7EAEF"):
    assert hexcolor in base_image
assert "#F9E6AC" in base_image and "#C8E1FA" in controls["imgTimelineSel"]["Properties"]["Image"]
assert "#106EBE" in controls["imgTimelineSel"]["Properties"]["Image"]
assert controls["lblSumTime"]["Properties"]["Text"].count("varSelectedStart") >= 2
assert "Parent.Width < 810" in controls["conInfo"]["Properties"]["Height"]
assert controls["ddRoom"]["Properties"]["Visible"] == '=ddInterviewMode.Selected.Value = "onsite"'
assert controls["btnBack"]["Properties"]["OnSelect"] == "=Back()"
assert all(controls[n]["Control"] == "GroupContainer@1.5.0" for n in ("conRoot", "conScroll", "conInfo", "conStatus", "conBody", "conTimeline", "conSelect", "conSummary", "conAdvanced"))
assert controls["conAdvanced"]["Properties"]["Height"].count("varAdvOpen") >= 1
for name in ("galTA", "galRoom", "galEvents"):
    assert "varAdvOpen" in controls[name]["Properties"]["Visible"], name
assert "Mid(ThisItem.StartUtc" in controls["lblEvent"]["Properties"]["Text"]
assert 'Set(varManualKey, "|")' in on_visible and "Set(varAdvOpen, false)" in on_visible
assert not re.search(r"varSelMode|varWindowStart|varWindowEnd", text), "Window preselection state must not return"
custom = controls["btnValidateCustom"]["Properties"]["OnSelect"]
assert "CountIf(colWindows, StartAt <= s && EndAt >= e) = 1" in custom
assert "s > Now() && e > s" in custom and "Now() < varExpiresAt" in custom
assert custom.index("Set(varSelectedStart, Blank())") < custom.index("CountIf(colWindows")
expiry = controls["tmrExpiry"]["Properties"]["OnTimerEnd"]
assert "Reset(txtCustomStart)" in expiry and "Reset(txtCustomEnd)" in expiry
slots = controls["galAvailableSlots"]["Properties"]
assert "Set(varCurrentTime, Now())" in expiry
assert "varSelectedStart <= varCurrentTime" in expiry
assert "Clear(colSelectedSlots)" in expiry and "Set(varSelectedStart, Blank())" in expiry
assert "Filter(colSlots, StartAt > varCurrentTime)" in slots["Items"]
assert "Set(varCurrentTime, Now())" in slots["OnSelect"]
assert "clickedSlot.StartAt <= varCurrentTime" in slots["OnSelect"]
assert "Set(varCurrentTime, Now())" in controls["btnAcceptResponse"]["Properties"]["OnSelect"]
assert controls["txtNotes"]["Control"] == "ModernTextInput@1.1.4"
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
