(() => {
    if (window.parent === window) return;

    let site;
    try {
        site = window.parent.document.documentElement;
    } catch {
        return;
    }

    const designer = document.documentElement;
    const tokens = ['bg', 'panel', 'panel2', 'ink', 'muted', 'line', 'accent', 'button-ink', 'code-bg', 'code-ink', 'notice-ink'];

    function syncTheme() {
        const theme = site.dataset.theme;
        if (theme !== 'light' && theme !== 'dark') return;
        const styles = window.parent.getComputedStyle(site);
        for (const token of tokens) {
            designer.style.setProperty(`--site-${token}`, styles.getPropertyValue(`--${token}`));
        }
        designer.dataset.siteTheme = theme;
    }

    syncTheme();
    new MutationObserver(syncTheme).observe(site, { attributes: true, attributeFilter: ['data-theme'] });
})();
