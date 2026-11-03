// Managed by ~/.computer: home/zen-profile/user.js, stowed into the Zen profile
// by dotfiles_stow_zen_profile() in scripts/dotfiles.sh. Zen reapplies these
// on every launch, so changing one in Settings or about:config won't stick;
// edit it here. Unlike prefs.js, they also survive a Zen profile reset.

// Load chrome/userChrome.css (also stowed in from this repo).
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);

// Website appearance: Light (0 = dark, 1 = light, 2 = automatic). Automatic
// would follow Zen's own window theme (dark), not macOS. chrome/userChrome.css
// keeps this applied in fullscreen too.
user_pref("layout.css.prefers-color-scheme.content-override", 1);

// Window theme: Dark (same values as above; Zen defaults to 2, automatic).
user_pref("zen.view.window.scheme", 0);

// Layout: multiple toolbars instead of a single one, no New Tab button in the
// tab sidebar, URL bar stays put instead of floating while typing, no Glance.
user_pref("zen.view.use-single-toolbar", false);
user_pref("zen.tabs.show-newtab-vertical", false);
user_pref("zen.urlbar.behavior", "normal");
user_pref("zen.glance.enabled", false);

// Address bar: no search engine suggestions.
user_pref("browser.urlbar.suggest.engines", false);

// New tab page: shortcuts on; search box and sponsored stories off.
user_pref("browser.newtabpage.activity-stream.feeds.topsites", true);
user_pref("browser.newtabpage.activity-stream.showSearch", false);
user_pref("browser.newtabpage.activity-stream.showSponsored", false);

// Don't offer to save passwords or payment cards, and no breach alerts.
user_pref("signon.rememberSignons", false);
user_pref("signon.management.page.breach-alerts.enabled", false);
user_pref("extensions.formautofill.creditCards.enabled", false);

// No DNS prefetching, link prefetching, or speculative connections.
user_pref("network.dns.disablePrefetch", true);
user_pref("network.prefetch-next", false);
user_pref("network.http.speculative-parallel-limit", 0);

// No picture-in-picture button over videos.
user_pref("media.videocontrols.picture-in-picture.video-toggle.enabled", false);
