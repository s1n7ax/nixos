{ config, ... }:
{
  imports = [
    ./profiles/s1n7ax
    ./profiles/work

    ./extensions.nix
    # about:config changes
    # ./librewolf/config.nix
  ];

  programs.firefox = {
    enable = config.features.web.enable;
    configPath = "${config.xdg.configHome}/mozilla/firefox";

    # ---- POLICIES ----
    # Check about:policies#documentation for options.
    policies = {
      AutofillCreditCardEnabled = false;
      BackgroundAppUpdate = false;
      AppAutoUpdate = false;
      DisableAppUpdate = false;
      PasswordManagerEnabled = false;
      OfferToSaveLogins = false;
      OfferToSaveLoginsDefault = false;
      SearchSuggestEnabled = false;
      DisableMasterPasswordCreation = false;
      DisablePasswordReveal = true;
      DisableTelemetry = true;
      DNSOverHTTPS = {
        Enabled = true;
        ProviderURL = "https://mozilla.cloudflare-dns.com";
      };
      DisableFirefoxStudies = true;
      DisableSecurityBypass = {
        InvalidCertificate = true;
        SafeBrowsing = true;
      };
      EnableTrackingProtection = {
        Value = true;
        Locked = true;
        Cryptomining = true;
        Fingerprinting = true;
        EmailTracking = true;
      };
      FirefoxHome = {
        Search = false;
        TopSites = false;
        SponsoredTopSites = false;
        Highlights = false;
        Pocket = false;
        SponsoredPocket = false;
        Snippets = false;
        Locked = true;
      };
      FirefoxSuggest = {
        WebSuggestions = false;
        SponsoredSuggestions = false;
        ImproveSuggest = false;
        Locked = false;
      };
      Homepage = {
        Locked = true;
        StartPage =
          if config.features.web.firefox.blankStartPage.enable then "none" else "previous-session";
      };
      HttpAllowlist = [ "192.168.1.110" ];
      HttpsOnlyMode = "force_enabled";
      HardwareAcceleration = true;
      DisablePocket = true;
      DisableFirefoxAccounts = true;
      DisableAccounts = true;
      DisableFirefoxScreenshots = true;
      OverrideFirstRunPage = "";
      OverridePostUpdatePage = "";
      DontCheckDefaultBrowser = true;
      DisplayBookmarksToolbar = "always"; # alternatives: "always" or "newtab"
      DisplayMenuBar = "default-off"; # alternatives: "always", "never" or "default-on"
      SearchBar = "unified"; # alternative: "separate"
    };
  };
}
