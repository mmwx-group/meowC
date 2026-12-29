// ignore_for_file: invalid_annotation_target
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:bett_box/clash/core.dart';
import 'package:bett_box/common/common.dart';
import 'package:bett_box/meowx/config/subscription_headers.dart';
import 'package:bett_box/meowx/config/subscription_meta.dart';
import 'package:bett_box/meowx/state/installation_secret.dart' show subscriptionDevices;
import 'package:bett_box/meowx/state/mesh_whitelist.dart';
import 'package:bett_box/state.dart' show globalState;
import 'package:bett_box/meowx/state/selection_sync.dart';
import 'package:bett_box/meowx/state/subscription_meta_store.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'clash_config.dart';

part 'generated/profile.freezed.dart';
part 'generated/profile.g.dart';

typedef SelectedMap = Map<String, String>;

@freezed
abstract class SubscriptionInfo with _$SubscriptionInfo {
  const factory SubscriptionInfo({
    @Default(0) int upload,
    @Default(0) int download,
    @Default(0) int total,
    @Default(0) int expire,
  }) = _SubscriptionInfo;

  factory SubscriptionInfo.fromJson(Map<String, Object?> json) =>
      _$SubscriptionInfoFromJson(json);

  static int? _parseValue(String? value) {
    if (value == null) return null;
    return int.tryParse(value) ?? double.tryParse(value)?.toInt();
  }

  factory SubscriptionInfo.formHString(String? info) {
    if (info == null) return const SubscriptionInfo();
    final list = info.split(';');
    Map<String, int?> map = {};
    for (final i in list) {
      final keyValue = i.trim().split('=');
      if (keyValue.length < 2) continue;
      map[keyValue[0]] = _parseValue(keyValue[1]);
    }
    return SubscriptionInfo(
      upload: map['upload'] ?? 0,
      download: map['download'] ?? 0,
      total: map['total'] ?? 0,
      expire: map['expire'] ?? 0,
    );
  }
}

extension SubscriptionInfoExtension on SubscriptionInfo {
  String? get expireDesc {
    if (expire > 0) {
      final expireDate =
          DateTime.fromMillisecondsSinceEpoch(expire * 1000).show;
      final isExpired =
          expire * 1000 < DateTime.now().millisecondsSinceEpoch;
      return isExpired
          ? '${appLocalizations.expired} · $expireDate'
          : expireDate;
    }
    return total > 0 ? appLocalizations.infiniteTime : null;
  }
}

@freezed
abstract class Profile with _$Profile {
  const factory Profile({
    required String id,
    String? label,
    String? currentGroupName,
    @Default('') String url,
    DateTime? lastUpdateDate,
    required Duration autoUpdateDuration,
    SubscriptionInfo? subscriptionInfo,
    @Default(true) bool autoUpdate,
    @Default({}) SelectedMap selectedMap,
    // MeowX：selectedMap 里记住的节点的标识（节点名 → 标识），节点改名后靠它认回原来选的，见 resolveSelections
    @JsonKey(name: 'meow-selected-node-ids') @Default({}) Map<String, String> selectedNodeIds,
    @Default({}) Set<String> unfoldSet,
    @Default(OverrideData()) OverrideData overrideData,
    @JsonKey(includeToJson: false, includeFromJson: false)
    @Default(false)
    bool isUpdating,
    @Default(true) bool useScriptOverride,
    String? ageSecretKey,
    @JsonKey(name: 'group-switches') @Default({}) Map<String, bool> groupSwitches,
    // 只记出口与前置的来源、名称。生成运行配置时再从本机订阅读取节点参数。
    @JsonKey(name: 'dialer-overrides') @Default({}) Map<String, String> dialerOverrides,
  }) = _Profile;

  factory Profile.fromJson(Map<String, Object?> json) =>
      _$ProfileFromJson(json);

  factory Profile.normal({String? label, String url = '', String? ageSecretKey}) {
    return Profile(
      label: label,
      url: url,
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      autoUpdateDuration: defaultUpdateDuration,
      ageSecretKey: ageSecretKey,
    );
  }
}

@freezed
abstract class OverrideData with _$OverrideData {
  const factory OverrideData({
    @Default(false) bool enable,
    @Default(OverrideRule()) OverrideRule rule,
  }) = _OverrideData;

  factory OverrideData.fromJson(Map<String, Object?> json) =>
      _$OverrideDataFromJson(json);
}

extension OverrideDataExt on OverrideData {
  List<String> get runningRule {
    if (!enable) {
      return [];
    }
    return rule.rules.map((item) => item.value).toList();
  }
}

@freezed
abstract class OverrideRule with _$OverrideRule {
  const factory OverrideRule({
    @Default(OverrideRuleType.override) OverrideRuleType type,
    @Default([]) List<Rule> overrideRules,
    @Default([]) List<Rule> addedRules,
  }) = _OverrideRule;

  factory OverrideRule.fromJson(Map<String, Object?> json) =>
      _$OverrideRuleFromJson(json);
}

extension OverrideRuleExt on OverrideRule {
  List<Rule> get rules => switch (type == OverrideRuleType.override) {
    true => overrideRules,
    false => addedRules,
  };

  OverrideRule updateRules(List<Rule> Function(List<Rule> rules) builder) {
    if (type == OverrideRuleType.added) {
      return copyWith(addedRules: builder(addedRules));
    }
    return copyWith(overrideRules: builder(overrideRules));
  }
}

extension ProfilesExt on List<Profile> {
  Profile? getProfile(String? profileId) {
    final index = indexWhere((profile) => profile.id == profileId);
    return index == -1 ? null : this[index];
  }
}

/// 档案名回落：title → content-disposition → URL 主机名 → 「订阅」
String? _hostLabel(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? null : host;
}

extension ProfileExtension on Profile {
  ProfileType get type =>
      url.isEmpty == true ? ProfileType.file : ProfileType.url;

  bool get realAutoUpdate => url.isEmpty == true ? false : autoUpdate;

  Future<void> checkAndUpdate() async {
    final isExists = await check();
    if (!isExists) {
      if (url.isNotEmpty) {
        await update();
      }
    }
  }

  Future<bool> check() async {
    final profilePath = await appPath.getProfilePath(id);
    return await File(profilePath).exists();
  }

  Future<File> getFile() async {
    final path = await appPath.getProfilePath(id);
    final file = File(path);
    final isExists = await file.exists();
    if (!isExists) {
      await file.create(recursive: true);
    }
    return file;
  }

  Future<int> get profileLastModified async {
    final file = await getFile();
    return (await file.lastModified()).microsecondsSinceEpoch;
  }

  /// MeowX：[requestHeaders] 是额外的请求头（主控推送触发的重拉带 `mmwx-refresh: push`）。
  Future<Profile> update({bool validate = true, Map<String, String>? requestHeaders}) async {
    // MeowX：回的是通用订阅（分享链接）就换 clash.meta 的 UA 再要一次，见 fetchClashSubscription；
    // 本主控的订阅另带 X-MeowX-Mesh: on|off（喵窝白名单直连，见 lib/meowx/state/mesh_whitelist.dart）
    final account = globalState.config.meow.account;
    // 过期的会话仍保留账号昵称和本地订阅。退出登录或尚未完成登录时不信任仅记住的主控地址。
    final headers = await subscriptionDevices.headers(
      url,
      account.token.isNotEmpty || account.nickname.isNotEmpty ? account.host : null,
      meowSubscriptionRequestHeaders(id, url, requestHeaders),
    );
    final response = await fetchClashSubscription(
      (ua) => request.getFileResponseForUrl(url, userAgent: ua, extraHeaders: headers),
      (r) => r.data as List<int>,
    );
    final disposition = response.headers['content-disposition']?.firstOrNull;
    final userinfo = response.headers['subscription-userinfo']?.firstOrNull;
    // MeowX：妙妙屋X 主控还会给 profile-title（可 base64:）与 profile-update-interval（小时）
    final title = subscriptionTitle(response.headers['profile-title']?.firstOrNull);
    final interval = response.headers['profile-update-interval']?.firstOrNull;
    final saved = await copyWith(
      label: label ?? title ?? utils.getFileNameForDisposition(disposition) ?? _hostLabel(url) ?? '订阅',
      autoUpdateDuration: interval == null ? autoUpdateDuration : subscriptionUpdateInterval(interval),
      subscriptionInfo: SubscriptionInfo.formHString(userinfo),
    ).saveFile(response.data, validate: validate);
    // MeowX：内容写好了再记下主控给的订阅键 / rev / 实时通道凭证（mmwx-* 应答头，没有就记空），
    // 订阅自动更新与只读实时通道靠它们（见 lib/meowx/state/realtime_sync.dart）
    await subscriptionMetaStore.record(
      saved.id,
      SubscriptionMeta.fromHeaders(url, (name) => response.headers[name]?.firstOrNull, now: DateTime.now().millisecondsSinceEpoch),
    );
    return saved;
  }

  Future<Profile> saveFile(Uint8List bytes, {bool validate = true}) async {
    String content = utf8.decode(bytes);
    final key = ageSecretKey;
    if (key != null && key.isNotEmpty) {
      try {
        final decrypted = await clashCore.decryptAgeConfig(content, key);
        if (decrypted.isNotEmpty) {
          content = decrypted;
        }
      } catch (_) {}
    }
    content = utils.patchYamlConfig(content);
    if (validate) {
      final message =
          await clashCore.validateConfig(content, ageSecretKey: ageSecretKey);
      if (message.isNotEmpty) {
        final patched = utils.patchValidateConfig(content);
        if (patched != content) {
          final patchedMessage =
              await clashCore.validateConfig(patched, ageSecretKey: ageSecretKey);
          if (patchedMessage.isEmpty) {
            content = patched;
          } else {
            throw message;
          }
        } else {
          throw message;
        }
      }
    }
    final file = await getFile();
    final resolved = await _meowResolveSelections(file, content);
    await file.writeAsString(content);
    return copyWith(
      lastUpdateDate: DateTime.now(),
      selectedMap: resolved?.selectedMap ?? selectedMap,
      selectedNodeIds: resolved?.nodeIds ?? selectedNodeIds,
    );
  }

  /// MeowX：订阅文件要换成 [content] 之前，把保存的选择按节点标识跟过去（节点只是改了名时认回原来选的；
  /// 主控开了「节点名称追加流量与有效期」时用量一变名字就变）。见 resolveSelections。不用换时返回 null
  Future<({SelectedMap selectedMap, Map<String, String> nodeIds})?> _meowResolveSelections(File file, String content) async {
    if (selectedMap.isEmpty || !await file.exists()) return null;
    try {
      final previous = await file.readAsString();
      if (previous == content) return null;
      final saved = selectedMap, savedIds = selectedNodeIds;
      return await Isolate.run(
        () => resolveSelections(previousYaml: previous, updatedYaml: content, saved: saved, savedIds: savedIds),
      );
    } catch (e) {
      commonPrint.log('resolve selections after profile update failed: $e');
      return null;
    }
  }

  Future<Profile> saveFileWithString(String value) async {
    String content = value;
    final key = ageSecretKey;
    if (key != null && key.isNotEmpty) {
      try {
        final decrypted = await clashCore.decryptAgeConfig(content, key);
        if (decrypted.isNotEmpty) {
          content = decrypted;
        }
      } catch (_) {}
    }
    content = utils.patchYamlConfig(content);
    final message =
        await clashCore.validateConfig(content, ageSecretKey: ageSecretKey);
    if (message.isNotEmpty) {
      final patched = utils.patchValidateConfig(content);
      if (patched != content) {
        final patchedMessage =
            await clashCore.validateConfig(patched, ageSecretKey: ageSecretKey);
        if (patchedMessage.isEmpty) {
          content = patched;
        } else {
          throw message;
        }
      } else {
        throw message;
      }
    }
    final file = await getFile();
    final resolved = await _meowResolveSelections(file, content);
    await file.writeAsString(content);
    return copyWith(
      lastUpdateDate: DateTime.now(),
      selectedMap: resolved?.selectedMap ?? selectedMap,
      selectedNodeIds: resolved?.nodeIds ?? selectedNodeIds,
    );
  }
}
