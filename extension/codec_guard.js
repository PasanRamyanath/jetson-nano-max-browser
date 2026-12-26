/**
 * Tegra210 / Jetson Nano In-Browser Codec Guard (runs at document_start in MAIN world).
 * Blocks AV1 (av01) and 10-bit VP9 Profile 2 (vp09.02) so inline browser videos
 * (YouTube Shorts, previews, embedded players) fall back to lightweight 8-bit H.264/VP9
 * instead of stalling the Cortex-A57 CPU.
 */
(() => {
  const BLOCKED_RE = /\b(av01|vp09\.02)\b/i;

  if (window.MediaSource && typeof window.MediaSource.isTypeSupported === "function") {
    const origIsTypeSupported = window.MediaSource.isTypeSupported.bind(window.MediaSource);
    window.MediaSource.isTypeSupported = function (type) {
      if (typeof type === "string" && BLOCKED_RE.test(type)) {
        return false;
      }
      return origIsTypeSupported(type);
    };
  }

  if (window.HTMLMediaElement && typeof window.HTMLMediaElement.prototype.canPlayType === "function") {
    const origCanPlayType = window.HTMLMediaElement.prototype.canPlayType;
    window.HTMLMediaElement.prototype.canPlayType = function (type) {
      if (typeof type === "string" && BLOCKED_RE.test(type)) {
        return "";
      }
      return origCanPlayType.call(this, type);
    };
  }
})();
