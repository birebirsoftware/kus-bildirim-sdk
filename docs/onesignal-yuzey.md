<!-- Ajanın 2026-12-11 tarihli araştırma notu (İngilizce). Yalnızca belgelerden ve herkese açık API adlarından çıkarıldı; OneSignal kodu yok. UNVERIFIED işaretli maddeler gerçek sayfadan doğrulanmalı. -->

# OneSignal public client SDK surface (docs + public type listings only)

Method/type names and signatures only. No implementation code copied.
Gaps are flagged "UNVERIFIED". Several pages were read via a summarizing fetcher, so verify load-bearing items against the pages themselves.

## 1. React Native v5 (react-native-onesignal 5.x)
Sources: https://documentation.onesignal.com/docs/en/mobile-sdk-reference ; https://documentation.onesignal.com/docs/en/react-native-sdk-setup ; https://github.com/OneSignal/react-native-onesignal (src/index.ts, src/OSNotification.ts types). Setup page: RN 0.79+, New Architecture, `react-native-onesignal@^5.7.0`; build flags `ONESIGNAL_DISABLE_LOCATION` (5.5.0+), `ONESIGNAL_DISABLE_IN_APP_MESSAGES` (5.7.0+). v5 note: foreground notifications display automatically.

### Root and Debug
| Method | Signature | Behavior |
|---|---|---|
| OneSignal.initialize | (appId: string): void | Init SDK; call at app start |
| OneSignal.login | (externalId: string): void | Set External ID; anonymous data kept if ID is new, discarded if ID already exists. Call each launch. No JWT arg in RN |
| OneSignal.logout | (): void | Revert to anonymous user |
| OneSignal.setConsentRequired | (required: boolean): void | Gate SDK until consent given |
| OneSignal.setConsentGiven | (granted: boolean): void | Grant consent |
| Debug.setLogLevel | (level: LogLevel): void | LogLevel: None, Fatal, Error, Warn, Info, Debug, Verbose |
| Debug.setAlertLevel | (level: LogLevel): void | Visual (alert) log level |

### User
| Method/event | Signature | Behavior |
|---|---|---|
| getOnesignalId / getExternalId | (): Promise<string\|null> | IDs; empty/null until assigned |
| addEventListener / removeEventListener | ('change', (e: UserChangedState) => void) | User state change; e.current has onesignalId, externalId |
| setLanguage | (code: string) | Language |
| addAlias / addAliases / removeAlias / removeAliases | (label,id) / (Record) / (label) / (string[]) | Aliases |
| addEmail / removeEmail / addSms / removeSms | (string) | Email/SMS subscriptions |
| addTag / addTags / removeTag / removeTags | (k,v) / (Record<string,string>) / (k) / (string[]) | Tags |
| getTags | (): Promise<{[k]:string}> | Read tags |
| trackEvent | (name: string, properties?: Record<string,unknown>) | Custom event |

### User.pushSubscription
| Method | Signature | Behavior |
|---|---|---|
| addEventListener / removeEventListener | ('change', (e: PushSubscriptionChangedState) => void) | e.previous / e.current each have id, token, optedIn |
| getIdAsync / getTokenAsync / getOptedInAsync | Promise<string\|null> / Promise<string\|null> / Promise<boolean> | Current values |
| getPushSubscriptionId / getPushSubscriptionToken / getOptedIn | sync getters | DEPRECATED (use *Async) |
| optIn / optOut | (): void | Toggle push opt-in (separate from OS permission) |

### Notifications
| Method/event | Signature | Behavior |
|---|---|---|
| requestPermission | (fallbackToSettings?: boolean\|null): Promise<boolean> | OS prompt; optionally fall back to settings |
| getPermissionAsync | Promise<boolean> | Current permission |
| hasPermission | boolean | DEPRECATED |
| canRequestPermission | Promise<boolean> | Whether OS prompt can still be shown |
| permissionNative | Promise<OSNotificationPermission> | iOS only; native status |
| registerForProvisionalAuthorization | (handler:(granted:boolean)=>void) | iOS only |
| clearAll | (): void | Clear all notifications |
| removeNotification | (id: number) | Android only (androidNotificationId) |
| removeGroupedNotifications | (groupKey: string) | Android only |
| addEventListener 'click' | (e: NotificationClickEvent) | e.notification (OSNotification), e.result: NotificationClickResult {actionId, url} |
| addEventListener 'foregroundWillDisplay' | (e: NotificationWillDisplayEvent) | e.notification, e.preventDefault(), e.getNotification(); display() on e.notification to show after prevent |
| addEventListener 'permissionChange' | (granted: boolean) | Permission changed |

### OSNotification fields (RN; types.src/OSNotification.ts, docs: https://documentation.onesignal.com/docs/en/osnotification-payload)
- Shared: notificationId, title, body, additionalData, launchURL, sound, actionButtons (object[]), rawPayload.
- Android: groupKey, groupMessage, groupedNotifications, ledColor, priority, smallIcon, largeIcon, bigPicture, collapseId, fromProjectNumber, smallIconAccentColor, lockScreenVisibility, androidNotificationId. Native docs also list templateId, templateName, sentTime, ttl, backgroundImageLayout (deprecated).
- iOS: badge, badgeIncrement, subtitle, category, threadId, templateId, templateName, attachments, mutableContent, contentAvailable, relevanceScore, interruptionLevel.
- Click result: actionId (null when body tapped), url (launch URL if set).

### InAppMessages
| Method/event | Signature | Behavior |
|---|---|---|
| addTrigger / addTriggers / removeTrigger / removeTriggers / clearTriggers | (k,v:string) / Record / (k) / (string[]) / () | Local triggers |
| setPaused / getPaused | (boolean) / Promise<boolean> | Pause IAM display |
| addEventListener 'click' | (e: InAppMessageClickEvent) | e.message.messageId, e.result {actionId, urlTarget, url, closingMessage} |
| 'willDisplay' / 'didDisplay' / 'willDismiss' / 'didDismiss' | (e) | e.message.messageId |

### Location and Session
| Method | Signature | Behavior |
|---|---|---|
| Location.requestPermission | (): void | Prompt for location |
| Location.setShared / isShared | (boolean) / Promise<boolean> | Share location with OneSignal |
| Session.addOutcome / addUniqueOutcome / addOutcomeWithValue | (name) / (name) / (name, value: string\|number) | Outcomes (unique = once per influencing message, or per session) |

### LiveActivities (iOS only)
| Method | Signature | Behavior |
|---|---|---|
| enter | (activityId, token, handler?) | Associate activity ID with push token |
| exit | (activityId, handler?) | DEPRECATED/unsupported in cross-platform SDKs per docs |
| setPushToStartToken / removePushToStartToken | (activityType, token) / (activityType) | iOS 17.2+ |
| setupDefault / startDefault | (options?) / (activityId, attributes, content) | Default Live Activity helpers |

### JWT Identity Verification in RN v5 (status)
Per https://documentation.onesignal.com/docs/en/identity-verification: GA on native Android (5.9.0+), native iOS (5.8.0+) and Web (160900+). React Native, Expo, Flutter, Unity, Cordova, Capacitor, MAUI are NOT supported ("coming soon"): `login` has no JWT parameter in RN, and no `updateUserJwt` or "jwt invalidated" event exists in the RN type listing (checked index.ts). Docs warn: do not enable the dashboard toggle (Settings > Keys & IDs > Token Identity Verification) if any client uses a cross-platform SDK. Claims: iss=App ID, exp <= 1h, identity.external_id, optional subscriptions (email/SMS must be listed).
Native reference: Android `login(externalId, jwt)`, `updateUserJwt(externalId, jwt)`, `addUserJwtInvalidatedListener` (event.externalId); iOS `login(externalId:token:)`, `updateUserJwt(externalId:token:)`, `OSUserJwtInvalidatedListener.onUserJwtInvalidated(event:)`; Web `login(id, jwt)`, `updateUserJwt`, event `userJwtInvalidated`. `updateUserJwt` resumes a login queued after HTTP 401.

## 2. React Native v4 (4.x, legacy)
Source: https://github.com/OneSignal/react-native-onesignal/tree/4.5.3 (src/index.ts, src/models/Subscription.ts); docs: https://documentation.onesignal.com/docs/en/mobile-sdk-reference (v4 legacy not covered there). All v4 is superseded by v5.
| Group | Methods |
|---|---|
| Init | setAppId(appId) |
| Consent | setRequiresUserPrivacyConsent(bool), provideUserConsent(bool), userProvidedPrivacyConsent(): Promise<bool>, requiresUserPrivacyConsent() |
| External ID | setExternalUserId(id, authHashOrCb?, cb?), removeExternalUserId(cb?) |
| Tags | sendTag(k,v), sendTags(obj), getTags(cb), deleteTag(k), deleteTags(keys) |
| Device | getDeviceState(): Promise<DeviceState\|null>, setLanguage(lang, ok?, err?) |
| Push | promptForPushNotificationsWithUserResponse(fallbackToSettings?, cb), registerForProvisionalAuthorization(cb) (iOS), disablePush(bool), unsubscribeWhenNotificationsAreDisabled(bool) |
| Handlers | setNotificationWillShowInForegroundHandler(h(NotificationReceivedEvent)) (call event.complete(notif\|null)), setNotificationOpenedHandler(h(OpenedEvent)), setInAppMessageClickHandler, setInAppMessageLifecycleHandler({onWillDisplayInAppMessage,onDidDisplayInAppMessage,onWillDismissInAppMessage,onDidDismissInAppMessage}), clearHandlers() |
| Observers | addPermissionObserver, addSubscriptionObserver, addEmailSubscriptionObserver, addSMSSubscriptionObserver, plus clear*Observers() |
| Email/SMS | setEmail(email, authCode?, cb?), logoutEmail(cb?), setSMSNumber(num, authCode?, cb?), logoutSMSNumber(cb?) |
| IAM | addTrigger(k,v), addTriggers(obj), removeTriggerForKey, removeTriggersForKeys, getTriggerValueForKey, pauseInAppMessages(bool) |
| Outcomes | sendOutcome(name, cb?), sendUniqueOutcome, sendOutcomeWithValue(name, value, cb?) |
| Location | setLocationShared(bool), isLocationShared(), promptLocation() |
| Notifications | postNotification(jsonString, ok?, err?), clearOneSignalNotifications(), removeNotification(id) and removeGroupedNotifications(groupKey) (Android), setLaunchURLsInApp(bool) (iOS) |
| Live Activity | enterLiveActivity(id, token, cb?), exitLiveActivity(id, cb?) |
| Debug | setLogLevel(nsLevel, visualLevel) |

DeviceState fields: userId, pushToken, emailUserId, emailAddress, smsUserId, smsNumber, isSubscribed, isPushDisabled, isEmailSubscribed, isSMSSubscribed, hasNotificationPermission, notificationPermissionStatus (iOS 0..4).
Observer change shape: ChangeEvent {from, to}. PermissionChange {status, hasPrompted, provisional, areNotificationsEnabled}; SubscriptionChange {userId, pushToken, isSubscribed, isPushDisabled}; Email/SMS changes {emailAddress|smsNumber, *UserId, is*Subscribed}.
v4 OpenedEvent shape: UNVERIFIED (file not fetched; v5 equivalent is NotificationClickEvent).

## 3. Native and other platforms (brief)
Sources: https://documentation.onesignal.com/docs/en/mobile-sdk-reference ; https://documentation.onesignal.com/docs/en/service-extensions ; https://documentation.onesignal.com/docs/en/ios-sdk-setup ; https://documentation.onesignal.com/docs/en/web-sdk-reference ; https://documentation.onesignal.com/docs/en/flutter-sdk-setup

### Android native v5 (Kotlin)
| Item | Note |
|---|---|
| OneSignal.initWithContext(context, appId) | Init (Application.onCreate) |
| login(externalId[, profile][, jwt]) / loginSuspend | profile overload 5.11.0+; OneSignalUserProfile.builder() |
| User observer: onUserStateChange; push: onPushSubscriptionChange; permission: onNotificationPermissionChange(granted) | Listener interfaces |
| Click: onClick(event); foreground: onWillDisplay(event) with event.preventDefault()/display() | Interface names INotificationClickListener / INotificationLifecycleListener: names UNVERIFIED in fetched text (reference page lists the methods only) |
| INotificationServiceExtension.onNotificationReceived(INotificationReceivedEvent) | event.notification, preventDefault(), display(); registered via manifest meta-data `com.onesignal.NotificationServiceExtension` |

### iOS native v5
| Item | Note |
|---|---|
| OneSignal.initialize(appId, withLaunchOptions:) | In didFinishLaunching |
| Notifications.requestPermission(_:fallbackToSettings:), setBadgeCount(_:) (when swizzling disabled) | Provisional auth: docs page silent; RN exposes registerForProvisionalAuthorization |
| NSE: target OneSignalNotificationServiceExtension, product OneSignalExtension; calls OneSignalExtension.didReceiveNotificationExtensionRequest and serviceExtensionTimeWillExpireRequest | |
| App Group `group.<bundle id>.onesignal`; Info.plist key `OneSignal_app_groups_key` | Shared storage app/NSE |
| Listeners: onNotificationPermissionDidChange, onPushSubscriptionDidChange(state:), onUserStateDidChange(state:), onWillDisplayNotification, onClick | |

### Web SDK v16
- Load OneSignalSDK.page.js with defer; `window.OneSignalDeferred.push(async (OneSignal) => ...)`.
- `OneSignal.init` options: appId, requiresUserPrivacyConsent, safari_web_id, promptOptions.slidedown.prompts[] (type, autoPrompt, delay, text, categories), notifyButton{...}, welcomeNotification, persistNotification, webhooks, autoResubscribe, notificationClickHandlerMatch/Action, serviceWorkerParam{scope}, serviceWorkerPath.
- Notifications: requestPermission(), isPushSupported(), setDefaultUrl/Title, permission; events permissionChange, permissionPromptDisplay, click, foregroundWillDisplay, dismiss.
- Slidedown: promptPush, promptPushCategories, promptSms, promptEmail, promptSmsAndEmail (opts {force:true}); event slidedownShown.
- User: login(id, jwt?), logout, updateUserJwt, alias/tag/email/sms/language/trackEvent methods, onesignalId, externalId; events change, userJwtInvalidated. PushSubscription: optIn, optOut, id, token, optedIn, event change.
- Service worker: OneSignalSDKWorker.js (path overridable by serviceWorkerPath).

### Flutter v5 (onesignal_flutter ^5.9.x)
Same v5 namespaces (OneSignal.initialize, Debug, Notifications, Location, InAppMessages, User, LiveActivities). Differences: Flutter-style naming of listeners (addClickListener, addForegroundLifecycleListener, addPermissionObserver, User addObserver, addLifecycleListener); IAM pause getter is `arePaused()`; click result field `launchUrl`; requires Flutter 3.41+; `ONESIGNAL_DISABLE_LOCATION` (5.6.0+) / `ONESIGNAL_DISABLE_IN_APP_MESSAGES` (5.9.0+). No JWT support yet.

## 4. Push payload identification (public docs)
Sources: https://documentation.onesignal.com/docs/en/osnotification-payload ; search snippets.
- Every OneSignal notification carries a `custom` object; `custom.i` is the notification ID and is the documented way to tell OneSignal pushes from other providers. Docs say `custom` is required for SDK processing.
- additionalData comes from the REST `data` field (limit 2048 bytes inside a 4096-byte payload). On iOS, `additional_data_is_root_payload` moves those fields to the APNs root instead of inside `custom`.
- `custom.a` (additional data) is only evidenced by a 2016 GitHub issue (iOS code reading customData["a"]); `custom.u` (launch URL), Android `alert`/`title`/`grp`/`o` (buttons) keys: NOT confirmed in any public doc fetched. Treat as UNVERIFIED; the OSNotification field names above (launchURL, groupKey, actionButtons, etc.) are the documented client-visible mapping.
- Client behaviors that depend on payload: click result actionId and url, launchURL auto-open (iOS `setLaunchURLsInApp` in v4), grouping (groupKey/groupMessage), badge/badgeIncrement, collapseId, content-available/mutable-content for the iOS NSE, and Live Activity/IAM data.

## Not verified
Exact v4 OpenedEvent/NotificationReceivedEvent fields, v5 Android listener interface type names, and the payload short keys a/u/grp/o. The docs fetcher truncated the mobile reference after ~100k chars and a short remainder was read.
