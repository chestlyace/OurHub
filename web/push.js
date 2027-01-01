// Browser side of lib/core/services/push_browser_web.dart.
(() => {
  const describe = (subscription) => {
    if (!subscription) return null;
    const { endpoint, keys } = subscription.toJSON();
    return JSON.stringify({
      endpoint,
      p256dh: keys.p256dh,
      auth: keys.auth,
      timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
    });
  };

  const manager = async () => (await navigator.serviceWorker.ready).pushManager;

  const toBytes = (base64url) =>
    Uint8Array.from(atob(base64url.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));

  const supported =
    'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;

  const current = async () => (await manager()).getSubscription();

  // Whoever looks at the app needs no notification about its messages.
  const clearChat = async () => {
    if (!supported || document.visibilityState !== 'visible') return;
    const registration = await navigator.serviceWorker.ready;
    (await registration.getNotifications({ tag: 'chat' })).forEach((n) => n.close());
  };
  document.addEventListener('visibilitychange', clearChat);
  clearChat();

  window.twofoldPush = {
    supported,
    get blocked() {
      return supported && Notification.permission === 'denied';
    },
    current: async () => describe(await current()),
    unsubscribe: async () => {
      await (await current())?.unsubscribe();
    },
    onTap: (open) => {
      // The tap that opened the app, from sw.js.
      const address = new URL(location.href);
      const tag = address.searchParams.get('open');
      if (tag) {
        address.searchParams.delete('open');
        history.replaceState(history.state, '', address);
        setTimeout(() => open(tag));
      }
      navigator.serviceWorker?.addEventListener('message', ({ data }) => {
        if (data.opened) open(data.opened);
      });
    },
    subscribe: async (publicKey) => {
      // First, while the browser still counts this as a response to the tap.
      if ((await Notification.requestPermission()) !== 'granted') return null;
      // A subscription made with an older server key would make subscribe() fail.
      await (await current())?.unsubscribe();
      return describe(await (await manager()).subscribe({
        userVisibleOnly: true,
        applicationServerKey: toBytes(publicKey),
      }));
    },
  };
})();
