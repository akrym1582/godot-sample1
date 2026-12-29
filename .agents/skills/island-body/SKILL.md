---
name: island-body
description: Blenderで人物や新規キャラクターの三面図、全身の比率、頭身、腕脚、手指、膝の屈曲や武器の構えを作る・直す時に使う。
---

# 人体の造形

1. **最初に正面・側面・背面の三面図を確認する。** [共通の制作手順](../island-review/references/character.md)に従い、揃っていれば再利用する。不足時は新規なら設定画やラフ、既存なら修正前のモデルから作成する。頭頂・肩・肘・手首・膝・接地線をそろえ、正面の幅と側面の厚みを別々に見る。
2. [部位別の手順](references/guide.md)を読む。以下は新規の静止原型を作る例。既存モデルには[撮影手順](../island-review/references/guide.md)の `--source` を使い、原本を維持する。

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/study-body-01 --height 1.68 --heads 6.5 --shoulder 0.125 --outfit base --three-views
```

3. `three_views.png` を開く。腕を開いた姿勢で左右差を測り、腕下げ、握り、着座、着地で関節のつぶれを確認する。髪や衣装を外したときの体形も比較する。
4. 同じ角度で修正前後を比較し、実測と目視結果、静止原型では未検証の動きを区別する。[原型の実装](scripts/body.py)の既定値はキャラクターごとに見直す。
