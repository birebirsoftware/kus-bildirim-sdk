#import <KusBildirimSpec/KusBildirimSpec.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>

#if __has_include(<KusBildirimReactNative/KusBildirimReactNative-Swift.h>)
#import <KusBildirimReactNative/KusBildirimReactNative-Swift.h>
#else
#import "KusBildirimReactNative-Swift.h"
#endif

/// Ön plan kararı beklerken native tarafın tanıdığı süre (KusForegroundEvent.decisionSeconds); kopya o zaman silinir.
static const NSTimeInterval kForegroundDecisionSeconds = 25;

/// JS yüklenmeden: bildirime tıklanarak açılışta tıklamanın kaçmaması için bildirim merkezi delegesi uygulamanın açılışı
/// biterken kurulur. (+load'ı RCT_EXPORT_MODULE kullanır.)
__attribute__((constructor)) static void KusSetupEarly(void)
{
  [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                    object:nil
                                                     queue:nil
                                                usingBlock:^(__unused NSNotification *note) {
                                                  [KusBildirimBridge setupEarly];
                                                }];
}

/// JS'ten (src/NativeKusBildirim.ts) Kuş iOS SDK'sına köprü. İş SDK'dadır; burası yalnızca tür çevirir.
/// Arayüz başlıkta değil burada: pod'un Swift modülü C++ başlıklarını göremez.
@interface KusBildirimModule : NativeKusBildirimSpecBase <NativeKusBildirimSpec>
@end

@implementation KusBildirimModule {
  NSMutableArray<KusListenerHandle *> *_handles;
  KusListenerHandle *_clickHandle;
  KusListenerHandle *_foregroundHandle;
  NSMutableDictionary<NSString *, KusForegroundDecision *> *_foregroundEvents;
}

RCT_EXPORT_MODULE(KusBildirim)

- (instancetype)init
{
  if (self = [super init]) {
    _handles = [NSMutableArray new];
    _foregroundEvents = [NSMutableDictionary new];
  }
  return self;
}

/// RN olay köprüsünü modül oluştuktan sonra bağlar. Dinleyiciler ondan önce (ya da köprüsü hiç bağlanmayan bir örnekte)
/// tetiklenirse emitOn… boş std::function çağırır ve uygulama SIGABRT ile kapanır; o yüzden dinleyiciler burada kurulur.
- (void)setEventEmitterCallback:(EventEmitterCallbackWrapper *)eventEmitterCallbackWrapper
{
  [super setEventEmitterCallback:eventEmitterCallbackWrapper];
  if (_handles.count > 0) {
    return;
  }
  __weak KusBildirimModule *weakSelf = self;
  [_handles addObject:[KusBildirimBridge addPermissionObserver:^(BOOL granted) {
              [weakSelf emitOnPermissionChange:@{@"granted" : @(granted)}];
            }]];
  [_handles addObject:[KusBildirimBridge addSubscriptionObserver:^(NSDictionary<NSString *, id> *change) {
              [weakSelf emitOnSubscriptionChange:change];
            }]];
}

- (void)invalidate
{
  // Yeniden yüklemede (geliştirme) eski modülün dinleyicileri kalmasın
  for (KusListenerHandle *handle in _handles) {
    [handle remove];
  }
  [_clickHandle remove];
  [_foregroundHandle remove];
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:(const facebook::react::ObjCTurboModule::InitParams &)params
{
  return std::make_shared<facebook::react::NativeKusBildirimSpecJSI>(params);
}

- (void)initialize:(NSString *)appId publicKey:(NSString *)publicKey apiUrl:(NSString *)apiUrl
{
  [KusBildirimBridge initializeWithAppId:appId publicKey:publicKey apiUrl:apiUrl];
}

- (void)setConsentRequired:(BOOL)required
{
  [KusBildirimBridge setConsentRequired:required];
}

- (void)setConsentGiven:(BOOL)given
{
  [KusBildirimBridge setConsentGiven:given];
}

- (void)setLogLevel:(double)level
{
  [KusBildirimBridge setLogLevel:(NSInteger)level];
}

- (void)login:(NSString *)externalId authHash:(NSString *)authHash
{
  [KusBildirimBridge login:externalId authHash:authHash];
}

- (void)logout
{
  [KusBildirimBridge logout];
}

- (void)getExternalId:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve(KusBildirimBridge.externalId ?: [NSNull null]);
}

- (void)setLanguage:(NSString *)language
{
  [KusBildirimBridge setLanguage:language];
}

- (void)addTags:(NSDictionary *)tags
{
  [KusBildirimBridge addTags:tags];
}

- (void)removeTags:(NSArray *)keys
{
  [KusBildirimBridge removeTags:keys];
}

- (void)getTags:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve([KusBildirimBridge getTags]);
}

- (void)getSubscriptionId:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve(KusBildirimBridge.subscriptionId ?: [NSNull null]);
}

- (void)getPushToken:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve(KusBildirimBridge.pushToken ?: [NSNull null]);
}

- (void)getOptedIn:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve(@(KusBildirimBridge.optedIn));
}

- (void)optIn
{
  [KusBildirimBridge optIn];
}

- (void)optOut
{
  [KusBildirimBridge optOut];
}

- (void)hasPermission:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [KusBildirimBridge getPermissionStatus:^(NSInteger status) {
    resolve(@(status == UNAuthorizationStatusAuthorized || status == UNAuthorizationStatusProvisional ||
              status == UNAuthorizationStatusEphemeral));
  }];
}

- (void)canRequestPermission:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [KusBildirimBridge getPermissionStatus:^(NSInteger status) {
    resolve(@(status == UNAuthorizationStatusNotDetermined || status == UNAuthorizationStatusProvisional));
  }];
}

- (void)permissionNative:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [KusBildirimBridge getPermissionStatus:^(NSInteger status) {
    resolve(@(status));
  }];
}

- (void)requestPermission:(BOOL)fallbackToSettings resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [KusBildirimBridge requestPermission:fallbackToSettings completion:^(BOOL granted) {
    resolve(@(granted));
  }];
}

- (void)registerForProvisionalAuthorization:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [KusBildirimBridge registerForProvisionalAuthorization:^(BOOL granted) {
    resolve(@(granted));
  }];
}

- (void)clearAll
{
  [KusBildirimBridge clearAll];
}

- (void)liveActivityEnter:(NSString *)activityId token:(NSString *)token
{
  [KusBildirimBridge liveActivityEnter:activityId token:token];
}

- (void)liveActivityExit:(NSString *)activityId
{
  [KusBildirimBridge liveActivityExit:activityId];
}

- (void)liveActivitySetPushToStartToken:(NSString *)activityType token:(NSString *)token
{
  [KusBildirimBridge liveActivitySetPushToStartToken:activityType token:token];
}

- (void)liveActivityRemovePushToStartToken:(NSString *)activityType
{
  [KusBildirimBridge liveActivityRemovePushToStartToken:activityType];
}

- (void)liveActivitySetupDefault:(BOOL)enablePushToStart enablePushToUpdate:(BOOL)enablePushToUpdate
{
  [KusBildirimBridge liveActivitySetupDefault:enablePushToStart enablePushToUpdate:enablePushToUpdate];
}

- (void)liveActivityStartDefault:(NSString *)activityId attributes:(NSDictionary *)attributes content:(NSDictionary *)content
{
  [KusBildirimBridge liveActivityStartDefault:activityId attributes:attributes content:content];
}

/// Yalnızca Android'de var.
- (void)removeNotification:(double)androidNotificationId
{
}

/// Yalnızca Android'de var.
- (void)removeGroupedNotifications:(NSString *)group
{
}

- (void)startClickEvents
{
  if (_clickHandle) {
    return;
  }
  __weak KusBildirimModule *weakSelf = self;
  _clickHandle = [KusBildirimBridge addClickListener:^(NSDictionary<NSString *, id> *event) {
    [weakSelf emitOnClick:event];
  }];
}

- (void)setForegroundHandling:(BOOL)enabled
{
  if (!enabled) {
    [_foregroundHandle remove];
    _foregroundHandle = nil;
    return;
  }
  if (_foregroundHandle) {
    return;
  }
  __weak KusBildirimModule *weakSelf = self;
  _foregroundHandle = [KusBildirimBridge addForegroundListener:^(KusForegroundDecision *decision, NSDictionary<NSString *, id> *notification) {
    [weakSelf waitForDecision:decision notification:notification];
  }];
}

/// Ana iş parçacığında (SDK dinleyicileri orada çağırır).
- (void)waitForDecision:(KusForegroundDecision *)decision notification:(NSDictionary<NSString *, id> *)notification
{
  NSString *eventId = [NSUUID UUID].UUIDString;
  @synchronized(_foregroundEvents) {
    _foregroundEvents[eventId] = decision;
  }
  __weak KusBildirimModule *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kForegroundDecisionSeconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    [weakSelf takeDecision:eventId];
  });
  [self emitOnForegroundWillDisplay:@{@"id" : eventId, @"notification" : notification}];
}

- (KusForegroundDecision *)takeDecision:(NSString *)eventId
{
  @synchronized(_foregroundEvents) {
    KusForegroundDecision *decision = _foregroundEvents[eventId];
    [_foregroundEvents removeObjectForKey:eventId];
    return decision;
  }
}

- (void)displayNotification:(NSString *)eventId
{
  [[self takeDecision:eventId] display];
}

@end
