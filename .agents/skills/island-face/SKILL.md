---
name: island-face
description: Blenderでキャラクターの似せ込み、輪郭と鼻・口の比率、横顔、あおり、顎下と首、目や髪の違和感を直す時に使う。
---

# 顔の造形

1. **最初に正面・側面・背面の三面図を確認する。** [共通の制作手順](../island-review/references/character.md)に従い、揃っていれば再利用する。不足時は新規なら設定画やラフ、既存なら修正前のモデルから作成する。顔は全体の頭身を見てから、正面・左右の斜め・横・上下の近景を足す。
2. [部位別の手順](references/guide.md)を読む。以下は新規の静止原型を作る例。既存モデルには[撮影手順](../island-review/references/guide.md)の `--source` を使い、原本を維持する。

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/study-face-01 --jaw 0.90 --spacing 0.16 --nose 0.85 --smile 0.024 --outfit base --views
```

3. `three_views.png` を開く。両目と耳で資料の向きを合わせ、頬から顎の輪郭、鼻先・唇・顎先の高さと奥行きの順で比べる。髪や目の別パーツを隠した状態でも顎裏と首を確認する。
4. 同じ角度で修正前後を比較し、実測と目視結果、静止原型では未検証の動きを区別する。[原型の実装](scripts/face.py)の既定値はキャラクターごとに見直す。
