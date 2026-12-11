// Expo config plugin: `npx expo prebuild` native projeye Kuş'un ayarlarını yazar. app.json:
//   "plugins": [["@birebirsoft/kus-react-native", { "mode": "production", "publicKey": "kus_pub_…", "apiUrl": "https://…" }]]
// Android'de FCM için Expo'nun kendi `android.googleServicesFile` ayarı kullanılır.
const { AndroidConfig, withAndroidManifest, withEntitlementsPlist, withInfoPlist } = require("expo/config-plugins");

/**
 * @param {object} props
 * @param {"development" | "production"} [props.mode] APNs ortamı (aps-environment); mağaza ve TestFlight için "production".
 * @param {string} [props.publicKey] kus_pub_ anahtarı; verilirse initialize'da yazmak gerekmez.
 * @param {string} [props.apiUrl] Kuş API adresi.
 * @param {string} [props.appGroup] Notification Service Extension ile paylaşılan App Group (group.…).
 * @param {boolean} [props.suppressLaunchURLs] Bildirim adresleri SDK tarafından açılmasın.
 * @param {boolean} [props.disableSwizzling] iOS'ta AppDelegate yöntemleri otomatik bağlanmasın.
 */
function withKus(config, props = {}) {
  const { mode = "development", publicKey, apiUrl, appGroup, suppressLaunchURLs, disableSwizzling } = props;
  if (mode !== "development" && mode !== "production") {
    throw new Error(`@birebirsoft/kus-react-native: mode "development" ya da "production" olmalı, "${mode}" verildi`);
  }

  config = withEntitlementsPlist(config, (c) => {
    c.modResults["aps-environment"] = mode;
    if (appGroup) {
      const groups = c.modResults["com.apple.security.application-groups"] ?? [];
      if (!groups.includes(appGroup)) c.modResults["com.apple.security.application-groups"] = [...groups, appGroup];
    }
    return c;
  });

  config = withInfoPlist(config, (c) => {
    const modes = c.modResults.UIBackgroundModes ?? [];
    if (!modes.includes("remote-notification")) c.modResults.UIBackgroundModes = [...modes, "remote-notification"];
    const keys = {
      KusPublicKey: publicKey,
      KusApiUrl: apiUrl,
      KusAppGroup: appGroup,
      KusSuppressLaunchURLs: suppressLaunchURLs,
      KusDisableSwizzling: disableSwizzling,
    };
    for (const [key, value] of Object.entries(keys)) if (value !== undefined) c.modResults[key] = value;
    return c;
  });

  config = withAndroidManifest(config, (c) => {
    const application = AndroidConfig.Manifest.getMainApplicationOrThrow(c.modResults);
    const metaData = {
      "com.birebirsoft.kus.publicKey": publicKey,
      "com.birebirsoft.kus.apiUrl": apiUrl,
      "com.birebirsoft.kus.suppressLaunchURLs": suppressLaunchURLs === undefined ? undefined : String(suppressLaunchURLs),
    };
    for (const [name, value] of Object.entries(metaData)) {
      if (value !== undefined) AndroidConfig.Manifest.addMetaDataItemToMainApplication(application, name, value);
    }
    return c;
  });

  return config;
}

module.exports = withKus;
