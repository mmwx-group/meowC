"""同版本文件不可替换。补传架构保留原记录，重复发布保持时间和下载链接。"""
from __future__ import annotations


def release_entry(key: str, previous: dict, proposed: dict, original: dict | None) -> dict:
    """调用方已检查版本顺序。提交前以预检快照保护本平台，其他平台可自由合并。"""
    before = ((original or {}).get('platforms') or {}).get(key) or {}
    same = previous.get('version') == proposed['version']
    if original is not None and previous != before and not same:
        raise SystemExit(f'{key} 在预检后已改变，请重新确认版本')
    result = dict(previous if same else proposed)
    if same:
        for field in ('build', 'core', 'image'):
            if field not in proposed:
                continue
            if field in previous and previous[field] != proposed[field]:
                raise SystemExit(f'{key} 同版本 {field} 不一致，停止发布')
            result[field] = proposed[field]

    old = {f['name']: f for f in previous.get('files', [])}
    files = dict(old) if same else {}
    for item in proposed.get('files', []):
        name = item['name']
        prior = files.get(name) or old.get(name)
        if prior:
            if not prior.get('sha256') or any(prior.get(k) != item.get(k)
                                               for k in ('sha256', 'size', 'kind', 'arch')):
                raise SystemExit(f'{key}/{name} 已有不同内容，必须使用新的文件名')
            if not same and name in old:
                raise SystemExit(f'{key}/{name} 已用于其他版本，停止发布')
        if name not in files:
            if any((f.get('kind'), f.get('arch')) == (item['kind'], item['arch']) for f in files.values()):
                raise SystemExit(f'{key} 同一架构和包型有多个文件，停止发布')
            files[name] = item
    if same and result == previous and files == old:
        return previous
    if 'files' in proposed:
        result['files'] = list(files.values())
    return result
