import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'crypto.dart';

/// 扫电视上的二维码，经局域网把登录码 / 订阅加密发给电视版 MeowX（安卓电视、Apple TV 是同一套格式）。
///
/// 一条 TCP 连接一问一答（与内核仓库 `src/tv_pair.rs` 对应）：
/// - 请求：`01` ‖ 手机临时 X25519 公钥 32B ‖ 长度 4B 大端 ‖ nonce 12B ‖ 密文 ‖ tag 16B（ChaCha20-Poly1305）
/// - 应答：长度 4B 大端 ‖ nonce ‖ 密文 ‖ tag，用同一把密钥
/// - 密钥 = HKDF-SHA256(X25519, salt = 手机公钥 ‖ 电视公钥, info = `meowx-tv-pair-v1`)，和主控 RPC 的派生办法相同
class TvInvite {
  const TvInvite({required this.name, required this.publicKey, required this.host, required this.port});

  final String name, host;
  final Uint8List publicKey;
  final int port;

  static bool _isInvite(Uri? uri) =>
      uri != null && uri.scheme == 'meowx' && uri.authority == 'tv-pair' && (uri.path.isEmpty || uri.path == '/') && !uri.hasFragment;

  static bool matches(String raw) => _isInvite(Uri.tryParse(raw.trim()));

  static const _invalid = TvPairException('这个二维码不完整，请在电视上重新打开');

  /// 二维码内容 → 邀请。地址或参数不明确时，不向电视发送任何内容。
  static TvInvite parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !_isInvite(uri)) throw _invalid;
    final Map<String, String> q;
    try {
      final values = uri.queryParametersAll;
      if (values.values.any((v) => v.length != 1)) throw _invalid;
      q = values.map((key, value) => MapEntry(key, value.single));
    } on FormatException {
      throw _invalid;
    }
    if (q['v'] != '1') throw const TvPairException('电视上的 MeowX 版本更新，请先更新手机上的 MeowX');
    final host = q['host'] ?? '';
    final port = int.tryParse(q['port'] ?? '') ?? 0;
    if (host.isEmpty || port < 1 || port > 65535) throw const TvPairException('二维码里没有电视的地址，请更新电视上的 MeowX');
    if (!_isLan(host)) throw const TvPairException('二维码里的地址不在局域网内，不能发送');
    final Uint8List key;
    try {
      key = base64Url.decode(base64Url.normalize(q['pk'] ?? ''));
    } on FormatException {
      throw _invalid;
    }
    if (key.length != 32) throw _invalid;
    final name = (q['name'] ?? '').trim();
    return TvInvite(name: name.isEmpty ? '电视' : String.fromCharCodes(name.runes.take(40)), publicKey: key, host: host, port: port);
  }

  /// 只认局域网的 IPv4：登录码能登进账户，不能让一张来路不明的二维码把它带到外面去
  static bool _isLan(String host) {
    final ip = InternetAddress.tryParse(host);
    if (ip == null || ip.type != InternetAddressType.IPv4) return false;
    final b = ip.rawAddress;
    return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254);
  }
}

class TvPairException implements Exception {
  const TvPairException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef TvReply = ({bool ok, String message});

const _info = 'meowx-tv-pair-v1';
const _limit = 64 * 1024;
const tvSubscriptionLimit = 20;

/// 发一次。[login] 是一次性登录码链接，[subscriptions] 是订阅地址（电视最后用的是第一份）。
/// 电视收到后要登录、拉订阅，都做完才回话，所以 [replyTimeout] 给得长。
Future<TvReply> sendToTv(
  TvInvite tv, {
  String? login,
  List<String> subscriptions = const [],
  String sender = '',
  Duration connectTimeout = const Duration(seconds: 6),
  Duration replyTimeout = const Duration(seconds: 90),
}) async {
  if (subscriptions.length > tvSubscriptionLimit) throw const TvPairException('一次最多发送 $tvSubscriptionLimit 份订阅');
  final own = await MeowCrypto.newEphemeral();
  final key = await MeowCrypto.deriveKey(ephemeral: own, masterPub: tv.publicKey, info: _info);
  final payload = {'login': ?login, 'subscriptions': subscriptions, 'sender': sender};
  final body = await MeowCrypto.seal(utf8.encode(json.encode(payload)), key: key, nonce: MeowCrypto.randomBytes(12));
  if (body.length > _limit) throw const TvPairException('要发送的内容太多，请少选几份订阅');

  final Socket socket;
  try {
    socket = await Socket.connect(tv.host, tv.port, timeout: connectTimeout);
  } on SocketException {
    throw TvPairException('连不上「${tv.name}」。请确认手机和电视在同一个网络，电视还停在二维码那一页；手机开着代理的话，先断开再试');
  }
  try {
    socket.add([1, ...(await own.extractPublicKey()).bytes, ..._be32(body.length), ...body]);
    final reply = await _read(socket).timeout(replyTimeout);
    final Object? decoded;
    try {
      decoded = json.decode(utf8.decode(await MeowCrypto.open(reply, key: key)));
    } catch (_) {
      throw const TvPairException('看不懂电视的回复，请在电视上刷新二维码后再扫一次');
    }
    if (decoded is! Map || decoded['ok'] is! bool || decoded['message'] is! String?) {
      throw const TvPairException('看不懂电视的回复，请在电视上刷新二维码后再扫一次');
    }
    return (ok: decoded['ok'] == true, message: decoded['message']?.toString() ?? '');
  } on TimeoutException {
    throw const TvPairException('电视一直没有回复，请看看电视上是不是已经导入了');
  } on SocketException {
    throw const TvPairException('和电视的连接断了，请再试一次');
  } finally {
    socket.destroy();
  }
}

Uint8List _be32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();

Future<Uint8List> _read(Socket socket) async {
  final got = BytesBuilder();
  int? length;
  await for (final chunk in socket) {
    got.add(chunk);
    if (length == null && got.length >= 4) {
      length = ByteData.sublistView(got.toBytes()).getUint32(0);
      if (length < 28 || length > _limit) throw const TvPairException('看不懂电视的回复，请在电视上刷新二维码后再扫一次');
    }
    if (length != null && got.length >= 4 + length) return Uint8List.sublistView(got.toBytes(), 4, 4 + length);
  }
  // 电视解不开（二维码用过一次就换新的）或正忙时会直接挂断
  throw const TvPairException('电视没有收下。二维码用过一次就会换新的，请重新扫电视上现在的二维码');
}
