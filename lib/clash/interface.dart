import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:bett_box/clash/message.dart';
import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/models/models.dart';

mixin ClashInterface {
  Future<bool> init(InitParams params);

  Future<bool> preload();

  Future<bool> shutdown();

  Future<bool> get isInit;

  Future<bool> forceGc({bool forceFreeOSMemory = false});

  FutureOr<String> validateConfig(String data, {String? ageSecretKey});

  FutureOr<String> decryptAgeConfig(String data, String ageSecretKey);

  FutureOr<Result> getConfig(
    String path, {
    String? ageSecretKey,
    String? providerName,
    Map<String, dynamic>? provider,
  });

  Future<Map<String, String>> generateAgeKeyPair();

  Future<Result<String>> convertAgeSecretKeyToPublicKey(String secretKey);

  Future<String> asyncTestDelay(String url, String proxyName, {String mode = ''});

  FutureOr<String> updateConfig(UpdateParams updateParams);

  FutureOr<String> setupConfig(SetupParams setupParams);

  // MeowX：返回核心的原始回包（整个信封的 JSON 字符串），由 getProxiesGroups 交给 worker isolate 去解。
  FutureOr<String> getProxies();

  FutureOr<String> changeProxy(ChangeProxyParams changeProxyParams);

  Future<bool> startListener();

  Future<bool> stopListener();

  FutureOr<String> getExternalProviders();

  FutureOr<String>? getExternalProvider(String externalProviderName);

  Future<String> updateGeoData(UpdateGeoDataParams params);

  Future<String> sideLoadExternalProvider({
    required String providerName,
    required String data,
  });

  Future<String> updateExternalProvider(String providerName);

  FutureOr<String> parseExternalProviderContent(String providerName);

  FutureOr<String> getTraffic();

  FutureOr<String> getTotalTraffic();

  FutureOr<String> getCountryCode(String ip);

  FutureOr<String> getMemory();

  FutureOr<String> getCoreStatus();

  FutureOr<void> resetTraffic();

  FutureOr<void> startLog();

  FutureOr<void> stopLog();

  Future<bool> crash();

  FutureOr<String> getConnections();

  FutureOr<bool> closeConnection(String id);

  FutureOr<bool> closeConnections({bool networkChange = false});

  FutureOr<bool> resetConnections();

  Future<bool> setState(CoreState state);

  FutureOr<bool> flushFakeIP();

  FutureOr<bool> flushDnsCache();

  Future<String> getMode();
}

mixin AndroidClashInterface {
  Future<bool> updateDns(String value);

  Future<AndroidVpnOptions?> getAndroidVpnOptions();

  Future<String> getCurrentProfileName();

  Future<DateTime?> getRunTime();
}

/// MeowX：超过这个长度（UTF-16 码元）的核心回包放到后台 isolate 解信封。
/// 连接快照（内层 JSON 以转义字符串嵌在信封里，几百条连接就是几百 KB）、代理组、整份配置都在这一档；
/// 日志 / 测速 / 普通回包只有几十到几百字节，起一个 isolate 反而更慢，照旧同步解。
const offMainDecodeThreshold = 32 * 1024;

/// 顶层函数：交给新 isolate 的闭包只带着 [message] 这一个字符串。
/// 写在监听回调里的话，闭包会连同所在对象（带 ReceivePort / Socket，发不过去）一起被捕获。
Future<Object?> _decodeOffMain(String message) =>
    Isolate.run(() => json.decode(message));

abstract class ClashHandlerInterface with ClashInterface {
  Map<String, Completer> callbackCompleterMap = {};

  /// MeowX：核心发来的一条原始消息（回包或推送）。Android 的 ReceivePort 与 Windows 的 socket 两处监听都走这里。
  void handleMessage(String message) {
    // 没人看请求页时，request 推送连信封都不解（见 ClashMessage.deferRequest）
    if (clashMessage.deferRequest(message)) return;
    // getProxies 的回包原样交给调用方，由它自己在 worker isolate 里解（见 _completeRawProxies）
    if (_completeRawProxies(message)) return;
    if (message.length <= offMainDecodeThreshold) {
      handleResult(ActionResult.fromJson(json.decode(message)));
      return;
    }
    // 大回包按 id 配对，晚一点、与后面的小消息乱序到达都不影响
    unawaited(_handleLargeMessage(message));
  }

  Future<void> _handleLargeMessage(String message) async {
    Object? decoded;
    try {
      decoded = await _decodeOffMain(message);
    } catch (e) {
      // isolate 起不来 / 结果传不回：退回原来的做法，在这边解
      commonPrint.log('decode core message off main failed: $e');
      decoded = json.decode(message);
    }
    handleResult(ActionResult.fromJson(decoded as Map<String, Object?>));
  }

  Future<void> handleResult(ActionResult result) async {
    // MeowX：取出即移除。以前只 complete 不移除，要等 safeFuture 的清理定时器（默认 30s 后）才删，
    // 已完成的 Completer 一直攥着回包——每秒一份连接快照要多活 30 秒，连接多时常驻几十 MB
    final completer = callbackCompleterMap.remove(result.id);
    try {
      switch (result.method) {
        case ActionMethod.message:
          clashMessage.controller.add(result.data);
          completer?.complete(true);
          return;
        case ActionMethod.getConfig:
        case ActionMethod.convertAgeSecretKeyToPublicKey:
          completer?.complete(result.toResult);
          return;
        case ActionMethod.generateAgeKeyPair:
          completer?.complete(result.data);
          return;
        case ActionMethod.getProxies:
          // MeowX：没走成 _completeRawProxies 的快路径时的兜底，重新包成同样形状的字符串
          completer?.complete(json.encode({'data': result.data}));
          return;
        default:
          completer?.complete(result.data);
          return;
      }
    } catch (e) {
      commonPrint.log('${result.id} error $e');
    }
  }

  // MeowX：getProxies 的回包有几百 KB 到几 MB（每个节点带延迟历史等十几个字段），不在这里（UI isolate）解码，
  // 原样把字符串交给调用方。核心的 ActionResult 按 id、method、data 的顺序输出（core/action.go），
  // 所以这类回包一定以下面的前缀开头；哪天对不上了就走常规的整包解码，见 handleResult 的 getProxies 分支。
  static const _rawProxiesPrefix = '{"id":"getProxies#';
  static const _rawIdStart = 7; // '{"id":"' 之后

  /// 是 getProxies 的回包就把原始字符串交给等它的调用方并返回 true；不是（或前缀对不上）返回 false，走常规解码。
  bool _completeRawProxies(String raw) {
    if (!raw.startsWith(_rawProxiesPrefix)) return false;
    final idEnd = raw.indexOf('"', _rawIdStart);
    if (idEnd <= 0) return false;
    // 没有等它的人（已超时）就丢掉，和 handleResult 里 completer 为空时一样
    final completer = callbackCompleterMap.remove(
      raw.substring(_rawIdStart, idEnd),
    );
    if (completer != null && !completer.isCompleted) {
      completer.complete(raw);
    }
    return true;
  }

  void sendMessage(String message);

  FutureOr<void> reStart();

  FutureOr<bool> destroy();

  Future<T> invoke<T>({
    required ActionMethod method,
    dynamic data,
    Duration? timeout,
    FutureOr<T> Function()? onTimeout,
    T? defaultValue,
  }) async {
    final id = '${method.name}#${utils.id}';

    // MeowX：handleResult 现在取出即移除，这里攥着局部变量，不再回头去表里取
    final completer = Completer<T>();
    callbackCompleterMap[id] = completer;

    dynamic mDefaultValue = defaultValue;
    if (mDefaultValue == null) {
      if (T == String) {
        mDefaultValue = '';
      } else if (T == bool) {
        mDefaultValue = false;
      } else if (T == Map) {
        mDefaultValue = <String, dynamic>{};
      }
    }

    sendMessage(json.encode(Action(id: id, method: method, data: data)));

    return completer.safeFuture(
      timeout: timeout,
      onLast: () {
        callbackCompleterMap.remove(id);
      },
      onTimeout:
          onTimeout ??
          () {
            return mDefaultValue;
          },
      functionName: id,
    );
  }

  @override
  Future<bool> init(InitParams params) {
    return invoke<bool>(
      method: ActionMethod.initClash,
      data: json.encode(params),
    );
  }

  @override
  Future<bool> setState(CoreState state) {
    return invoke<bool>(
      method: ActionMethod.setState,
      data: json.encode(state),
    );
  }

  @override
  shutdown() async {
    return await invoke<bool>(
      method: ActionMethod.shutdown,
      timeout: Duration(seconds: 1),
    );
  }

  @override
  Future<bool> get isInit {
    return invoke<bool>(method: ActionMethod.getIsInit);
  }

  @override
  Future<bool> forceGc({bool forceFreeOSMemory = false}) {
    return invoke<bool>(
      method: ActionMethod.forceGc,
      data: forceFreeOSMemory ? 'true' : 'false',
    );
  }

  @override
  FutureOr<String> validateConfig(String data, {String? ageSecretKey}) {
    final params = {
      'data': data,
      'age-secret-key': ageSecretKey ?? '',
    };
    return invoke<String>(
      method: ActionMethod.validateConfig,
      data: json.encode(params),
    );
  }

  @override
  FutureOr<String> decryptAgeConfig(String data, String ageSecretKey) {
    final params = {
      'data': data,
      'age-secret-key': ageSecretKey,
    };
    return invoke<String>(
      method: ActionMethod.decryptAgeConfig,
      data: json.encode(params),
    );
  }

  @override
  Future<String> updateConfig(UpdateParams updateParams) async {
    return await invoke<String>(
      method: ActionMethod.updateConfig,
      data: json.encode(updateParams),
      timeout: const Duration(seconds: 60),
    );
  }

  @override
  Future<Result> getConfig(
    String path, {
    String? ageSecretKey,
    String? providerName,
    Map<String, dynamic>? provider,
  }) async {
    final params = {
      'path': path,
      'provider': ?provider,
      'provider-name': ?providerName,
      'age-secret-key': ageSecretKey ?? '',
    };
    final res = await invoke<Result>(
      method: ActionMethod.getConfig,
      data: json.encode(params),
      timeout: const Duration(seconds: 60),
      defaultValue: Result.success(<String, dynamic>{}),
    );
    return res;
  }

  @override
  Future<String> setupConfig(SetupParams setupParams) async {
    final data = await Isolate.run(() => json.encode(setupParams));
    return await invoke<String>(
      method: ActionMethod.setupConfig,
      data: data,
      timeout: const Duration(seconds: 60),
    );
  }

  @override
  Future<bool> crash() {
    return invoke<bool>(method: ActionMethod.crash);
  }

  @override
  Future<String> getProxies() {
    return invoke<String>(
      method: ActionMethod.getProxies,
      timeout: Duration(seconds: 5),
    );
  }

  @override
  FutureOr<String> changeProxy(ChangeProxyParams changeProxyParams) {
    return invoke<String>(
      method: ActionMethod.changeProxy,
      data: json.encode(changeProxyParams),
    );
  }

  @override
  FutureOr<String> getExternalProviders() {
    return invoke<String>(method: ActionMethod.getExternalProviders);
  }

  @override
  FutureOr<String> getExternalProvider(String externalProviderName) {
    return invoke<String>(
      method: ActionMethod.getExternalProvider,
      data: externalProviderName,
    );
  }

  @override
  Future<String> updateGeoData(UpdateGeoDataParams params) {
    return invoke<String>(
      method: ActionMethod.updateGeoData,
      data: json.encode(params),
      timeout: Duration(minutes: 1),
    );
  }

  @override
  Future<String> sideLoadExternalProvider({
    required String providerName,
    required String data,
  }) {
    return invoke<String>(
      method: ActionMethod.sideLoadExternalProvider,
      data: json.encode({'providerName': providerName, 'data': data}),
    );
  }

  @override
  Future<String> updateExternalProvider(String providerName) {
    return invoke<String>(
      method: ActionMethod.updateExternalProvider,
      data: providerName,
      timeout: Duration(minutes: 1),
    );
  }

  @override
  Future<String> parseExternalProviderContent(String providerName) {
    return invoke<String>(
      method: ActionMethod.parseExternalProviderContent,
      data: providerName,
    );
  }

  @override
  FutureOr<String> getConnections() {
    return invoke<String>(method: ActionMethod.getConnections);
  }

  @override
  Future<bool> closeConnections({bool networkChange = false}) {
    return invoke<bool>(
      method: ActionMethod.closeConnections,
      data: networkChange ? {'networkChange': true} : null,
    );
  }

  @override
  Future<bool> resetConnections() {
    return invoke<bool>(method: ActionMethod.resetConnections);
  }

  @override
  Future<bool> closeConnection(String id) {
    return invoke<bool>(method: ActionMethod.closeConnection, data: id);
  }

  @override
  FutureOr<String> getTotalTraffic() {
    return invoke<String>(method: ActionMethod.getTotalTraffic);
  }

  @override
  FutureOr<String> getTraffic() {
    return invoke<String>(method: ActionMethod.getTraffic);
  }

  @override
  resetTraffic() {
    invoke(method: ActionMethod.resetTraffic);
  }

  @override
  startLog() {
    invoke(method: ActionMethod.startLog);
  }

  @override
  stopLog() {
    invoke<bool>(method: ActionMethod.stopLog);
  }

  @override
  Future<bool> startListener() {
    return invoke<bool>(method: ActionMethod.startListener);
  }

  @override
  stopListener() {
    return invoke<bool>(method: ActionMethod.stopListener);
  }

  @override
  Future<String> asyncTestDelay(String url, String proxyName, {String mode = ''}) {
    final delayParams = {
      'proxy-name': proxyName,
      'timeout': httpTimeoutDuration.inMilliseconds,
      'test-url': url,
      'mode': mode,
    };
    return invoke<String>(
      method: ActionMethod.asyncTestDelay,
      data: json.encode(delayParams),
      timeout: Duration(milliseconds: 6000),
      onTimeout: () {
        return json.encode(Delay(name: proxyName, value: -1, url: url));
      },
    );
  }

  @override
  FutureOr<String> getCountryCode(String ip) {
    return invoke<String>(method: ActionMethod.getCountryCode, data: ip);
  }

  @override
  FutureOr<String> getMemory() {
    return invoke<String>(method: ActionMethod.getMemory);
  }

  @override
  FutureOr<String> getCoreStatus() {
    return invoke<String>(method: ActionMethod.getCoreStatus);
  }

  @override
  FutureOr<bool> flushFakeIP() {
    return invoke<bool>(method: ActionMethod.flushFakeIP);
  }

  @override
  FutureOr<bool> flushDnsCache() {
    return invoke<bool>(method: ActionMethod.flushDnsCache);
  }

  @override
  Future<String> getMode() {
    return invoke<String>(method: ActionMethod.getMode);
  }

  @override
  Future<Map<String, String>> generateAgeKeyPair() async {
    final res = await invoke<Map>(
      method: ActionMethod.generateAgeKeyPair,
    );
    return res.map((key, value) => MapEntry(key.toString(), value.toString()));
  }

  @override
  Future<Result<String>> convertAgeSecretKeyToPublicKey(String secretKey) async {
    final res = await invoke<Result>(
      method: ActionMethod.convertAgeSecretKeyToPublicKey,
      data: secretKey,
      defaultValue: Result.error('error'),
    );
    return Result<String>(
      data: res.data?.toString(),
      type: res.type,
      message: res.message,
    );
  }
}
