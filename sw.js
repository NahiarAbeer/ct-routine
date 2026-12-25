// Shows a notification when a message arrives, even when the site is closed
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", e => e.waitUntil(self.clients.claim()));

self.addEventListener("push", e => {
  let m = {};
  try { m = e.data.json(); } catch (x) { /* empty message */ }
  e.waitUntil(self.registration.showNotification(m.title || "BUET BME Live Routine", {
    body: m.body || "Open the site to see what changed.",
    icon: "buet-icon.png"
  }));
});

// Tapping it opens the site, or brings the open one forward
self.addEventListener("notificationclick", e => {
  e.notification.close();
  e.waitUntil((async () => {
    const open = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const page = open.find(x => x.url.startsWith(self.registration.scope));
    if (page) return page.focus();
    return self.clients.openWindow(self.registration.scope);
  })());
});
