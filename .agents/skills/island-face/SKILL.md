---
name: island-face
description: Blenderで顔の輪郭、眼窩、目、鼻、口、顎を造形する時や、横顔や斜め顔の違和感を直す時に使う。
---

# 顔の造形

1. [制作資料とチェック項目](references/guide.md)を読む。新規試作か既存モデルの修正かを区別し、指定された画像・寸法・作風を優先する。既存の時は [検査手順](../island-review/references/guide.md)で変更前の記録を取る。
2. 新規試作はリポジトリ直下から次を実行する。4つの island-* を隣に置く。出力先は毎回新しい名前にする。実装は [face.py](scripts/face.py) を参照する。

```sh
blender -b --factory-startup --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/study-face-01 --jaw 0.90 --spacing 0.16 --nose 0.85 --smile 0.024 --outfit base --views
```

3. detail の3枚を開く。正面の輪郭、斜めの遠い目、側面の額から顎までの線を別々に判定し、最も大きな差を一つ修正する。
4. 修正前後の同じ角度を並べる。測定値、目視結果、未検証の動きを分けて報告する。生成物は静止した編集用原型。ゲームへの反映を求められたら既存の生成元と17骨の契約を確認し、原型で稼働中のモデルを置換しない。

設定画や変更前の画像がある場合は[輪郭比較と面構成の検査](../island-review/references/guide.md)を使い、同じ姿勢で --views --clay --transparent を指定する。衣装の動作検査は --source と --frames で複数時点を調べる。
