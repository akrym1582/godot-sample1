---
name: island-review
description: Blenderの人物試作を一括生成する時や、IslandLifeのTraveler.glb、衣装の貫通、骨数、三角形数、形状の変化を複数視点で検証する時に使う。
---

# 全身レビュー

1. [制作資料とチェック項目](references/guide.md)を読む。新規試作か既存モデルの修正かを区別し、指定された画像・寸法・作風を優先する。既存の時は [検査手順](../island-review/references/guide.md)で変更前の記録を取る。
2. 新規試作はリポジトリ直下から次を実行する。4つの island-* を隣に置く。出力先は毎回新しい名前にする。実装は [study.py](scripts/study.py) を参照する。

```sh
blender -b --factory-startup --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/study-review-01 --outfit yukata --pair Kimono,BaseLayer --views
```

3. report.json の bounds、triangles、tiny_faces と画像を読む。GLB を別の出力先で再読込して比較する。既存の Traveler の場合は資料の専用コマンドを優先する。
4. 修正前後の同じ角度を並べる。測定値、目視結果、未検証の動きを分けて報告する。生成物は静止した編集用原型。ゲームへの反映を求められたら既存の生成元と17骨の契約を確認し、原型で稼働中のモデルを置換しない。

設定画や変更前の画像がある場合は[輪郭比較と面構成の検査](../island-review/references/guide.md)を使い、同じ姿勢で --views --clay --transparent を指定する。衣装の動作検査は --source と --frames で複数時点を調べる。
