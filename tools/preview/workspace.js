(() => {
  "use strict";
  function start() {
    const detail = document.getElementById("detail-panel");
    const rows = document.getElementById("candidate-rows");
    if (!detail || !rows || !window.previewFixture || document.getElementById("preview-composition")) return;
    const mount = document.getElementById("preview-scheduling-mount");
    const nativePanel = document.getElementById("scheduling-panel");
    const nativeForm = document.getElementById("scheduling-form");
    const nativeTransitions = ["schedule-round1-button", "reschedule-round1-button"]
      .map(id => document.getElementById(id));
    if (!mount || !nativePanel || !nativeForm || nativeTransitions.some(button => !button)) return;
    const nativeAnchor = document.createComment("preview native scheduling anchor");
    nativePanel.after(nativeAnchor);
    const switcher = document.createElement("label");
    switcher.textContent = "Scheduling composition ";
    const method = document.createElement("select");
    method.id = "preview-composition";
    method.innerHTML = '<option value="native">Console scheduling</option><option value="synthetic">Synthetic simulation</option>';
    switcher.appendChild(method);
    const switchStatus = document.createElement("p");
    switchStatus.id = "preview-composition-status";
    switchStatus.setAttribute("role", "status");
    mount.append(switcher, switchStatus);
    const panel = document.createElement("section");
    panel.id = "preview-workspace";
    panel.setAttribute("aria-label", "Synthetic scheduling workspace");
    panel.innerHTML = `
      <h3>Synthetic scheduling workspace — simulation only</h3>
      <p class="preview-disclaimer">Invented availability and in-memory records only. No calendar event, invitation, email, or provider call is made.</p>
      <p id="preview-candidate"></p>
      <div class="preview-fields">
        <label>Format <select id="preview-mode"><option value="online">Online</option><option value="offline">Offline</option></select></label>
        <label>TA <select id="preview-ta"></select></label>
        <label id="preview-room-label" hidden>Room <select id="preview-room"></select></label>
        <label>Date (UTC+07) <input id="preview-date" type="date"></label>
        <label>Duration <select id="preview-duration"><option value="30">30 min</option><option value="45">45 min</option><option value="60">60 min</option></select></label>
        <label>Invented scenario <select id="preview-availability"><option value="mixed">Mixed</option><option value="free">All free</option><option value="ta-busy">TA busy</option><option value="room-busy">Room busy</option><option value="unknown">Unknown</option></select></label>
      </div>
      <p class="preview-grid-help">15-minute starts · UTC+07:00. Busy, unknown and incomplete intervals cannot be selected.</p>
      <div id="preview-grid" aria-label="Synthetic available start times"></div>
      <p id="preview-selection" aria-live="polite">Select a simulated free time.</p>
      <label id="preview-reason-label" hidden>Reschedule reason <input id="preview-reason" maxlength="1000"></label>
      <button id="preview-book" type="button" disabled>Simulate booking</button>
      <p id="preview-result" role="status" tabindex="-1">No simulation submitted.</p>`;
    const el = id => panel.querySelector(`#preview-${id}`);
    const nativeBusy = () => nativeForm.getAttribute("aria-busy") === "true";
    const controls = ["mode", "ta", "room", "date", "duration", "availability"].map(el);
    let candidateId = null, snapshot = null, selected = null, slots = [], generation = 0, pending = false;
    let composition = "native", nativeDraft = false, previousCandidate = null, operationPending = false;
    let lastResult = null, focusResultCandidate = null;
    const currentContext = () => !detail.hidden && !!detail.dataset.stage && !!candidateId &&
      rows.querySelector("tr.selected")?.dataset.candidateId === candidateId;
    const syntheticActive = () => composition === "synthetic" && panel.isConnected && !panel.hidden &&
      !nativePanel.isConnected && currentContext();
    nativeForm.addEventListener("input", event => { if (event.isTrusted) nativeDraft = true; });
    nativeForm.addEventListener("change", event => { if (event.isTrusted) nativeDraft = true; });
    nativeForm.addEventListener("reset", () => { nativeDraft = false; });
    const canSwitch = () => {
      const refresh = document.getElementById("refresh-button");
      if (!refresh || refresh.disabled || nativeBusy() || pending || operationPending || !currentContext() ||
          (composition === "native" ? !nativePanel.isConnected || panel.isConnected :
            nativePanel.isConnected || !panel.isConnected)) return false;
      try { return !window.previewFixture.snapshot(candidateId).coreUncertain; }
      catch { return false; }
    };
    method.addEventListener("change", () => {
      const desired = method.value;
      if (desired === composition) return;
      const refresh = document.getElementById("refresh-button");
      if (!["native", "synthetic"].includes(desired) || !canSwitch()) {
        method.value = composition;
        switchStatus.textContent = "Cannot switch while the Candidate context, an operation, or an outcome is uncertain.";
        return;
      }
      if (composition === "native" && nativeDraft &&
          !window.confirm("Discard the unsaved Console scheduling draft and switch composition?")) {
        method.value = composition;
        return;
      }
      if (!canSwitch()) {
        method.value = composition;
        switchStatus.textContent = "Cannot switch while the Candidate context, an operation, or an outcome is uncertain.";
        return;
      }
      // The Console refresh synchronously resets its availability and capability generations.
      // Detachment alone cannot cancel those in-flight callbacks or debounce timers.
      refresh.click();
      if (detail.dataset.stage || document.getElementById("candidate-details").children.length ||
          !document.getElementById("edit-candidate-button").hidden) {
        method.value = composition;
        switchStatus.textContent = "Cannot switch: the Console reset did not run.";
        synchronize();
        return;
      }
      generation++;
      invalidate();
      if (composition === "native") {
        if (nativeDraft) nativeForm.reset();
        nativeDraft = false;
        nativePanel.remove();
        mount.appendChild(panel);
      } else {
        panel.remove();
        nativeAnchor.before(nativePanel);
      }
      composition = desired;
      for (const button of nativeTransitions) button.inert = composition === "synthetic";
      mount.parentElement.dataset.previewComposition = composition;
      method.value = composition;
      switchStatus.textContent = composition === "native"
        ? "Console scheduling selected." : "Synthetic simulation selected; no provider booking.";
      synchronize();
    });
    const clock = index => {
      const minutes = 540 + index * 15;
      return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
    };
    const inputs = () => ({ mode: el("mode").value, taId: el("ta").value,
      roomId: el("mode").value === "offline" ? el("room").value : null,
      date: el("date").value, duration: Number(el("duration").value, 10), scenario: el("availability").value });
    function invalidate() {
      selected = null;
      el("book").disabled = true;
      el("selection").textContent = "Select a simulated free time.";
    }
    function clearContext() {
      generation++;
      pending = true;
      candidateId = null; snapshot = null;
      invalidate();
      panel.hidden = true;
    }
    function populate(select, data, id, name) {
      const previous = select.value;
      select.replaceChildren();
      for (const row of data) {
        const option = document.createElement("option");
        option.value = row[id]; option.textContent = row[name]; select.appendChild(option);
      }
      if (data.some(row => row[id] === previous)) select.value = previous;
    }
    function render() {
      invalidate();
      el("grid").replaceChildren();
      el("room-label").hidden = el("mode").value !== "offline";
      if (!candidateId || !snapshot) return;
      if (nativeBusy()) {
        el("selection").textContent = "Simulation unavailable while another Console operation is in progress.";
        return;
      }
      if (snapshot.coreUncertain) {
        el("selection").textContent = "Simulation blocked: an outcome is uncertain or session safety storage is unavailable. Refresh or reload is not reconciliation; do not retry.";
        return;
      }
      const canBook = snapshot.validScheduleState && (snapshot.candidate.os_sr_cand_stat === 100010002 && !snapshot.activeScheduleId ||
        snapshot.candidate.os_sr_cand_stat === 100010003 && !!snapshot.activeScheduleId);
      el("reason-label").hidden = !snapshot.activeScheduleId;
      el("book").textContent = snapshot.activeScheduleId ? "Simulate reschedule" : "Simulate booking";
      if (!canBook) {
        el("selection").textContent = "Simulation requires Waiting Manual Scheduling or one active Round 1 schedule.";
        return;
      }
      try { slots = window.previewFixture.availability(candidateId, inputs()).slots; }
      catch {
        el("selection").textContent = "Choose valid synthetic scheduling inputs.";
        return;
      }
      for (const slot of slots) {
        const button = document.createElement("button");
        button.type = "button"; button.className = `preview-slot ${slot.status}`;
        button.disabled = slot.status !== "free";
        button.textContent = `${clock(slot.index)} ${slot.status}`;
        button.setAttribute("aria-pressed", "false");
        button.addEventListener("click", () => {
          if (!syntheticActive() || pending || nativeBusy()) return;
          try { if (window.previewFixture.snapshot(candidateId).coreUncertain) return; }
          catch { return; }
          selected = { ...slot, input: JSON.stringify(inputs()) };
          for (const child of el("grid").children) child.setAttribute("aria-pressed", String(child === button));
          el("selection").textContent = `${clock(slot.index)} · ${inputs().duration} minutes · synthetic free`;
          el("book").disabled = false;
        });
        el("grid").appendChild(button);
      }
    }
    function synchronize() {
      const selectedRow = rows.querySelector("tr.selected");
      if (detail.hidden) { if (candidateId || !pending) clearContext(); return; }
      const next = selectedRow?.dataset.candidateId || null;
      if (!next) { if (candidateId || !pending) clearContext(); return; }
      if (next === candidateId && !pending) {
        const fresh = window.previewFixture.snapshot(next);
        if (fresh.version !== snapshot.version || fresh.coreUncertain !== snapshot.coreUncertain) { snapshot = fresh; render(); }
        return;
      }
      candidateId = next; snapshot = null; invalidate();
      if (previousCandidate && previousCandidate !== next) el("reason").value = "";
      previousCandidate = next;
      pending = false;
      panel.hidden = false;
      el("result").textContent = lastResult?.candidateId === next ? lastResult.message : "No simulation submitted.";
      try {
        snapshot = window.previewFixture.snapshot(next);
        el("candidate").textContent = `${snapshot.candidate.os_sr_cand_cnum} · ${snapshot.candidate.os_sr_cand_nm}`;
        populate(el("ta"), snapshot.tas, "os_sr_taid", "os_sr_ta_nm");
        populate(el("room"), snapshot.rooms, "os_sr_locid", "os_sr_loc_nm");
      } catch { candidateId = null; }
      render();
      if (focusResultCandidate) {
        if (focusResultCandidate === candidateId) el("result").focus();
        focusResultCandidate = null;
      }
    }
    const future = new Date(Date.now() + 14 * 86400000 + 7 * 3600000);
    el("date").value = future.toISOString().slice(0, 10);
    controls.forEach(control => {
      control.addEventListener("input", invalidate);
      control.addEventListener("change", render);
    });
    function submitSimulation() {
      if (!selected || !snapshot || !candidateId || pending || !syntheticActive() || nativeBusy() ||
          snapshot.coreUncertain) return;
      const id = candidateId;
      const returnFocus = document.activeElement === el("book");
      const currentGeneration = generation;
      try {
        const fresh = window.previewFixture.snapshot(id);
        if (fresh.coreUncertain || fresh.version !== snapshot.version || currentGeneration !== generation ||
            selected.input !== JSON.stringify(inputs()))
          throw new Error("STALE_CONTEXT");
      } catch {
        lastResult = null;
        try { snapshot = window.previewFixture.snapshot(id); render(); }
        catch { clearContext(); }
        el("result").textContent = "Nothing submitted: context changed. Select fresh simulated inputs.";
        if (returnFocus && !panel.hidden) el("result").focus();
        return;
      }
      let result;
      try {
        result = window.previewFixture.book(id, selected.token, crypto.randomUUID(),
          snapshot.activeScheduleId, el("reason").value);
      } catch (error) {
        lastResult = null;
        const knownRejection = ["INVALID_STATE", "STALE_OR_INVALID_ELIGIBILITY", "INVALID_CORRELATION",
          "RECEIPT_CONFLICT", "PREVIEW_REJECTED"].includes(error.message);
        invalidate();
        if (knownRejection) {
          el("result").textContent = "Simulation rejected without changes. Check the candidate state, reason, and current inputs.";
        } else {
          window.previewFixture.markUncertain(id);
          snapshot = window.previewFixture.snapshot(id); render();
          el("result").textContent = "Simulation outcome uncertain. Do not retry; refresh or reload is not reconciliation.";
        }
        if (returnFocus) el("result").focus();
        return;
      }
      try {
        const readback = window.previewFixture.snapshot(id);
        if (readback.version !== result.version ||
            !readback.schedules.some(row => row.os_sr_intvid === result.scheduleId) ||
            !readback.histories.some(row => row.os_sr_cshid === result.historyId) ||
            !readback.receipts.some(row => row.result.scheduleId === result.scheduleId) ||
            readback.candidate.os_sr_cand_stat !== result.status) throw new Error("READBACK_FAILED");
        snapshot = readback;
        render();
        lastResult = { candidateId: id, message: `Simulated ${result.operation} recorded and read back. No real event or invitation.` };
        el("result").textContent = lastResult.message;
        focusResultCandidate = returnFocus ? id : null;
        document.getElementById("refresh-button").click();
      } catch {
        lastResult = null;
        window.previewFixture.markUncertain(id);
        snapshot = window.previewFixture.snapshot(id); render();
        el("result").textContent = "Simulation outcome could not be confirmed. Do not retry; refresh or reload is not reconciliation.";
        if (returnFocus) el("result").focus();
      }
    }
    el("book").addEventListener("click", () => {
      if (operationPending) return;
      operationPending = true;
      try { submitSimulation(); }
      finally { operationPending = false; }
    });
    document.addEventListener("preview-core-dispatch", event => {
      if (event.detail.id === candidateId) clearContext();
    });
    document.addEventListener("click", event => {
      if (event.target.closest("#candidate-rows tr.candidate-row, #refresh-button")) clearContext();
    }, true);
    document.addEventListener("keydown", event => {
      if ((event.key === "Enter" || event.key === " ") && event.target.matches("#candidate-rows tr.candidate-row")) clearContext();
    }, true);
    new MutationObserver(synchronize).observe(rows, { childList: true, subtree: true, attributes: true, attributeFilter: ["class"] });
    new MutationObserver(synchronize).observe(detail, { attributes: true, attributeFilter: ["hidden"] });
    if (nativeForm) new MutationObserver(render).observe(nativeForm, { attributes: true, attributeFilter: ["aria-busy"] });
    synchronize();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
