// Service worker minimal : rend Agrafe installable (Dock, écran d'accueil).
// Aucune mise en cache : les données viennent toujours du serveur.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', () => {});
