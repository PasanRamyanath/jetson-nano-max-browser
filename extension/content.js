(() => {
  const videos = Array.from(document.querySelectorAll("video"));
  let bestVideo = videos.find((v) => !v.paused && !v.ended && v.readyState > 1) || videos[0] || null;
  let currentTime = 0;
  let directSrc = null;

  if (bestVideo) {
    currentTime = Math.floor(bestVideo.currentTime || 0);
    if (!bestVideo.paused) {
      bestVideo.pause();
    }
    const candidate = bestVideo.currentSrc || bestVideo.src || "";
    if (candidate && !candidate.startsWith("blob:")) {
      directSrc = candidate;
    }
  }

  // Non-intrusive toast confirmation
  const existing = document.getElementById("jetson-nvdec-toast");
  if (existing) existing.remove();

  const toast = document.createElement("div");
  toast.id = "jetson-nvdec-toast";
  const mins = Math.floor(currentTime / 60);
  const secs = String(currentTime % 60).padStart(2, "0");
  toast.textContent = currentTime >= 2
    ? `Handed off to Jetson NVDEC @ ${mins}:${secs}`
    : "Handed off to Jetson NVDEC";
  Object.assign(toast.style, {
    position: "fixed",
    top: "16px",
    right: "16px",
    zIndex: "2147483647",
    background: "rgba(18, 22, 26, 0.92)",
    color: "#76b900",
    padding: "10px 14px",
    borderRadius: "8px",
    fontFamily: "system-ui, sans-serif",
    fontSize: "13px",
    fontWeight: "600",
    boxShadow: "0 4px 16px rgba(0,0,0,0.35)",
    pointerEvents: "none"
  });
  document.documentElement.appendChild(toast);
  setTimeout(() => toast.remove(), 2500);

  return { currentTime, directSrc };
})();
