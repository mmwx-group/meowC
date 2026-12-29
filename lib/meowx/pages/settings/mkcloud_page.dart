import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/mkcloud.dart';
import '../me/me_kit.dart';

class MkcloudPage extends ConsumerStatefulWidget {
  const MkcloudPage({super.key});
  @override
  ConsumerState<MkcloudPage> createState() => _MkcloudPageState();
}

class _MkcloudPageState extends ConsumerState<MkcloudPage> {
  final id = TextEditingController();
  final secret = TextEditingController();
  String? validation;

  @override
  void dispose() {
    id.dispose();
    secret.dispose();
    super.dispose();
  }

  Future<void> add(MkcloudReporter model) async {
    setState(
      () => validation = mkcloudId(id.text) == null
          ? '请填写有效的 hosting_id 或产品 API 地址'
          : (!mkcloudKeyValid(secret.text) ? '请填写 pwl_ 开头的 API Key' : null),
    );
    if (validation != null) return;
    if (await model.put(id.text, secret.text) && mounted) {
      id.clear();
      secret.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(mkcloudProvider);
    return MeSubPage.list(
      title: mkcloudTitle,
      children: [
        const Text(mkcloudDescription),
        if (model.error != null)
          Text(
            model.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (model.products.isNotEmpty)
          MeSection(
            title: '已保存的产品',
            children: [
              MeSwitchRow(
                label: '自动加白',
                value: model.enabled,
                onChanged: model.toggle,
              ),
              for (final product in model.products)
                MeRow(
                  label: '产品 #$product',
                  subtitle: model.results[product] ?? '尚未上报',
                  trailing: IconButton(
                    tooltip: '从本机移除',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: model.saving
                        ? null
                        : () => model.remove(product),
                  ),
                ),
              if (model.enabled)
                TextButton(
                  onPressed: model.busy || model.saving
                      ? null
                      : () => model.report(),
                  child: Text(model.busy ? '正在上报…' : '立即加白'),
                ),
            ],
          ),
        MeSection(
          title: '添加产品或更换密钥',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: id,
                    decoration: const InputDecoration(
                      labelText: 'hosting_id 或产品 API 地址',
                    ),
                  ),
                  TextField(
                    controller: secret,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'API Key（pwl_…）',
                    ),
                  ),
                  if (validation != null)
                    Text(
                      validation!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: model.ready && !model.saving
                        ? () => add(model)
                        : null,
                    child: const Text('保存到本机'),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (model.error != null && model.products.isEmpty)
          TextButton(
            onPressed: model.clear,
            child: const Text('清除本机保存的 Mkcloud 凭据'),
          ),
      ],
    );
  }
}
