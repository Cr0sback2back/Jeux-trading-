// Service worker minimal : permet d'installer BourseLab comme une appli et d'afficher les alertes.
// Il ne met rien en cache, pour que les prix soient toujours à jour.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (e) => e.waitUntil(self.clients.claim()));
self.addEventListener("fetch", () => {});
// Clic sur une notification d'alerte : on ouvre (ou on remet au premier plan) le jeu
self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((list) => {
    for (const c of list) if ("focus" in c) return c.focus();
    return self.clients.openWindow ? self.clients.openWindow("./") : null;
  }));
});
