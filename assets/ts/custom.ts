window.addEventListener("load", () => {
    const toggleMenu = document.getElementById("toggle-menu");
    if (toggleMenu) {
        const syncExpanded = () => {
            toggleMenu.setAttribute("aria-expanded", String(toggleMenu.classList.contains("is-active")));
        };
        const observer = new MutationObserver(syncExpanded);
        observer.observe(toggleMenu, { attributes: true, attributeFilter: ["class"] });
        syncExpanded();
    }

    const darkModeBtn = document.getElementById("dark-mode-toggle");
    if (darkModeBtn) {
        const syncColorSchemeA11y = () => {
            const isDark = document.documentElement.dataset.scheme === "dark";
            darkModeBtn.setAttribute("aria-pressed", String(isDark));
            darkModeBtn.setAttribute(
                "aria-label",
                isDark ? "当前暗色模式，点击切换浅色模式" : "当前浅色模式，点击切换暗色模式"
            );
        };
        window.addEventListener("onColorSchemeChange", syncColorSchemeA11y);
        syncColorSchemeA11y();
    }
});
