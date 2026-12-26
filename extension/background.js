const HOST_NAME = "com.jetson.nvdec";
const YTDLP_HOST_RE = /youtube\.com|youtu\.be|twitch\.tv|vimeo\.com|dailymotion\.com|reddit\.com/i;

function registerContextMenus(useCookies) {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({
      id: "nvdec-play",
      title: "Play in Jetson NVDEC (1080p60 mpv)",
      contexts: ["page", "link", "video"]
    });
    chrome.contextMenus.create({
      id: "nvdec-play-4k",
      title: "Play 4K SDR in Jetson NVDEC (mpv)",
      contexts: ["page", "link", "video"]
    });
    chrome.contextMenus.create({
      id: "nvdec-queue",
      title: "Queue in Jetson NVDEC (mpv)",
      contexts: ["page", "link", "video"]
    });
    chrome.contextMenus.create({
      id: "nvdec-gst",
      title: "Play Zero-Copy GStreamer (nvv4l2decoder)",
      contexts: ["page", "link", "video"]
    });
    chrome.contextMenus.create({
      id: "nvdec-cookies",
      type: "checkbox",
      checked: Boolean(useCookies),
      title: "Pass Chromium Cookies (logged-in / private videos)",
      contexts: ["action", "page"]
    });
  });
}

async function getCookieSetting() {
  const data = await chrome.storage.local.get({ useCookies: false });
  return Boolean(data.useCookies);
}

chrome.runtime.onInstalled.addListener(async () => {
  const useCookies = await getCookieSetting();
  registerContextMenus(useCookies);
});

chrome.runtime.onStartup.addListener(async () => {
  const useCookies = await getCookieSetting();
  registerContextMenus(useCookies);
});

async function captureAndPauseTabVideo(tabId) {
  try {
    const results = await chrome.scripting.executeScript({
      target: { tabId },
      files: ["content.js"]
    });
    return results && results[0] && results[0].result ? results[0].result : { currentTime: 0, directSrc: null };
  } catch (err) {
    return { currentTime: 0, directSrc: null };
  }
}

async function sendToHost(action, targetUrl, tabId, isLinkClick) {
  let startTime = 0;
  let finalUrl = targetUrl;

  if (!isLinkClick && tabId) {
    const info = await captureAndPauseTabVideo(tabId);
    startTime = info.currentTime || 0;
    // If on a non-standard page with a direct MP4/WebM/HLS <video src>, prefer it when page URL isn't YouTube/Twitch/Vimeo
    if (info.directSrc && !YTDLP_HOST_RE.test(targetUrl)) {
      finalUrl = info.directSrc;
    }
  }

  const useCookies = await getCookieSetting();

  chrome.runtime.sendNativeMessage(
    HOST_NAME,
    { action, url: finalUrl, startTime, useCookies },
    (response) => {
      if (chrome.runtime.lastError) {
        console.error("Jetson NVDEC host error:", chrome.runtime.lastError.message);
      } else {
        console.log("Jetson NVDEC host response:", response);
      }
    }
  );
}

chrome.action.onClicked.addListener((tab) => {
  if (tab && tab.url) {
    sendToHost("play", tab.url, tab.id, false);
  }
});

chrome.commands.onCommand.addListener((command) => {
  if (command === "play-nvdec") {
    chrome.tabs.query({ active: true, currentWindow: true }, (tabs) => {
      if (tabs[0] && tabs[0].url) {
        sendToHost("play", tabs[0].url, tabs[0].id, false);
      }
    });
  }
});

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === "nvdec-cookies") {
    chrome.storage.local.set({ useCookies: Boolean(info.checked) });
    return;
  }

  const validLinkUrl =
    info.linkUrl && /^https?:\/\//i.test(info.linkUrl) ? info.linkUrl : null;
  const isLink = Boolean(validLinkUrl);
  const tabUrl = tab && tab.url ? tab.url : "";
  // Ignore MSE blob:/data: srcUrl on YouTube/Twitch/Vimeo so yt-dlp receives the page URL
  const validDirectSrc =
    info.srcUrl &&
    /^https?:\/\//i.test(info.srcUrl) &&
    !YTDLP_HOST_RE.test(tabUrl)
      ? info.srcUrl
      : null;

  const url = validLinkUrl || validDirectSrc || tabUrl;
  if (!url) return;

  const actionMap = {
    "nvdec-play": "play",
    "nvdec-play-4k": "play_4k",
    "nvdec-queue": "queue",
    "nvdec-gst": "gstreamer"
  };
  const action = actionMap[info.menuItemId] || "play";
  sendToHost(action, url, tab ? tab.id : null, isLink);
});
