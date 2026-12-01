import assert from 'node:assert/strict';
import { test } from 'node:test';
import { localizeDiagnostic, localizeError, preferredLocale, translator } from '../src/localization';
import { addLayer, demoProject, newProject } from '../src/project';

test('language preferences accept Korean and Japanese regions and fall back to English', () => {
  assert.equal(preferredLocale(['fr-FR', 'ko-KR', 'ja-JP']), 'ko');
  assert.equal(preferredLocale(['ja-JP', 'ko-KR']), 'ja');
  assert.equal(preferredLocale(['zh-CN', 'es']), 'en');
  assert.equal(preferredLocale(['en-US', 'ja']), 'en');
});

test('translated diagnostics retain the original animation paths and target IDs', () => {
  const ko = translator('ko');
  const ja = translator('ja');
  assert.equal(localizeDiagnostic(ko, 'Overlapping writes for badge.opacity'), 'badge.opacity의 애니메이션 구간이 겹칩니다.');
  assert.equal(localizeDiagnostic(ja, 'nodes[0].steps[1].duration must be positive and finite'),
    'nodes[0].steps[1].duration には 0 より大きい有限の数値が必要です。');
  assert.equal(localizeError(ja, new SyntaxError('Unexpected token')), 'JSON ファイルが無効です。');
  assert.equal(ko('Opened {name}.', { name: 'own-{target}.json' }), 'own-{target}.json을(를) 열었습니다.');
});

test('localized examples and generated layer labels keep portable target IDs', () => {
  const english = demoProject();
  const korean = demoProject(translator('ko'));
  const japanese = demoProject(translator('ja'));
  assert.deepEqual(korean.motion, english.motion);
  assert.deepEqual(japanese.motion, english.motion);
  assert.deepEqual(korean.scene.start.map(layer => layer.id), english.scene.start.map(layer => layer.id));
  assert.equal(japanese.scene.start.find(layer => layer.id === 'title')?.text, '到着を確認しました');
  const { layer } = addLayer(newProject(), 'start', 'shape', undefined, undefined, translator('ko')('Rectangle'));
  assert.equal(layer.id, 'rectangle');
  assert.equal(layer.name, '사각형');
});
