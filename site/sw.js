// Service worker minimal : permet d'installer BourseLab comme une appli.
// Il ne met rien en cache, pour que les prix soient toujours à jour.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (e) => e.waitUntil(self.clients.claim()));
self.addEventListener("fetch", () => {});
