"use strict";

(() => {
  const grid = document.getElementById("illustration-grid");
  const selection = document.getElementById("illustration-selection");
  const result = document.getElementById("illustration-result");
  const book = document.getElementById("illustration-book");
  const date = document.getElementById("illustration-date");
  const duration = document.getElementById("illustration-duration");
  const ta = document.getElementById("illustration-ta");
  const room = document.getElementById("illustration-room");
  const scenario = document.getElementById("illustration-scenario");
  let selected = null;
  const mode = () => document.querySelector('input[name="illustration-mode"]:checked').value;
  const time = minutes => `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;

  function intervalStatus(index) {
    if (scenario.value === "unknown") return "unknown";
    if (scenario.value === "ta-busy") return "busy";
    if (scenario.value === "room-busy") return mode() === "offline" ? "busy" : "free";
    if (scenario.value === "free") return "free";
    if (index >= 4 && index < 8 || index >= 20 && index < 24) return "busy";
    if (index >= 12 && index < 16) return "unknown";
    if (mode() === "offline" && index >= 26 && index < 28) return "busy";
    return "free";
  }

  function statusAt(index) {
    const count = Number(duration.value) / 15;
    if (index + count > 32) return "unknown";
    const statuses = Array.from({ length: count }, (_, offset) => intervalStatus(index + offset));
    return statuses.includes("busy") ? "busy" : statuses.includes("unknown") ? "unknown" : "free";
  }

  function render() {
    const offline = mode() === "offline";
    document.getElementById("illustration-room-field").hidden = !offline;
    document.getElementById("illustration-summary").textContent =
      `${date.value || "Choose a date"} · ${offline ? "Offline" : "Online"} · ${ta.value}${offline ? ` + ${room.value}` : ""} · ${duration.value} minutes`;
    grid.replaceChildren();
    for (let index = 0; index < 32; index++) {
      const status = statusAt(index);
      const button = document.createElement("button");
      button.type = "button";
      button.className = `slot ${status}`;
      button.setAttribute("aria-pressed", String(selected === index));
      button.setAttribute("aria-label", `${time(540 + index * 15)}, ${status}`);
      const clock = document.createElement("strong");
      const label = document.createElement("span");
      clock.textContent = time(540 + index * 15);
      label.textContent = status[0].toUpperCase() + status.slice(1);
      button.append(clock, label);
      button.addEventListener("click", () => { selected = index; updateSelection(); updatePressed(); });
      grid.append(button);
    }
    updateSelection();
  }

  function updatePressed() {
    [...grid.children].forEach((button, index) => button.setAttribute("aria-pressed", String(index === selected)));
  }

  function updateSelection() {
    const status = selected === null ? null : statusAt(selected);
    selection.textContent = status === null ? "Select a time to explore its status." :
      `${time(540 + selected * 15)}–${time(540 + selected * 15 + Number(duration.value))} · ${status.toUpperCase()} (illustrative)`;
    book.disabled = status !== "free" || !date.value;
    result.textContent = !date.value ? "Choose a date for this illustration. No real booking or invitation will be made." :
      "No simulation selected. No real booking or invitation will be made.";
  }

  for (const control of document.querySelectorAll('#illustration input, #illustration select')) {
    control.addEventListener("change", () => { selected = null; render(); });
  }
  book.addEventListener("click", () => {
    if (selected === null || statusAt(selected) !== "free" || !date.value) return;
    result.textContent = "Simulated booking status: complete in this illustration only. No calendar event, booking, email, or invitation was created.";
  });
  render();
})();
