(function (root, factory) {
  if (typeof module === 'object') module.exports = factory;
  else root.BizimSkorGooglePlayAttribution = factory(root.Capacitor);
})(typeof window === 'undefined' ? globalThis : window, function (capacitor) {
  let source;
  async function isGooglePlay() {
    if (!capacitor?.isNativePlatform?.() || capacitor.getPlatform?.() !== 'android') return false;
    if (source !== undefined) return source;
    try {
      const plugin = capacitor.registerPlugin?.('BizimSkorInstallSource')
        || capacitor.Plugins?.BizimSkorInstallSource;
      source = (await plugin?.getSource())?.googlePlay === true;
      return source;
    } catch {
      return false;
    }
  }

  function trackLogins({ session, record, root, doc }) {
    let recordedToken;
    let pendingToken;

    async function refresh() {
      const token = session();
      if (!token || token === recordedToken || token === pendingToken) return;
      pendingToken = token;
      try {
        if (!await isGooglePlay() || session() !== token) return;
        if (await record(token) && session() === token) recordedToken = token;
      } finally {
        if (pendingToken === token) pendingToken = undefined;
      }
    }

    const report = () => refresh().catch((error) => console.warn('Google Play login tracking', error?.message));
    root.addEventListener('bizimskor:session-ready', report);
    root.addEventListener('load', report);
    doc.addEventListener('visibilitychange', () => {
      if (doc.visibilityState === 'visible') report();
    });
    report();
    return refresh;
  }

  return { isGooglePlay, trackLogins };
});
