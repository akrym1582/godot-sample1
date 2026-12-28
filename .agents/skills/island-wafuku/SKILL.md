---
name: island-wafuku
description: Blenderで着物、浴衣、羽織、袴、帯、袖の重なりを設計し、右前や布の貫通を確認する時に使う。
---

# 和服の構造

1. [制作資料とチェック項目](references/guide.md)を読む。新規試作か既存モデルの修正かを区別し、指定された画像・寸法・作風を優先する。既存の時は [検査手順](../island-review/references/guide.md)で変更前の記録を取る。
2. 新規試作はリポジトリ直下から次を実行する。4つの island-* を隣に置く。出力先は毎回新しい名前にする。実装は [wafuku.py](scripts/wafuku.py) を参照する。

```sh
blender -b --factory-startup --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/study-wafuku-01 --outfit haori --sleeve 0.26 --pair Andon,Kimono --pair Haori,Obi --pair Kimono,BaseLayer --views
```

3. 前合わせ、衿の連続性、袖口と袖底、背中心を順に確認する。report.json の交差候補は画像と突き合わせ、接合部と露出を区別する。
4. 修正前後の同じ角度を並べる。測定値、目視結果、未検証の動きを分けて報告する。生成物は静止した編集用原型。ゲームへの反映を求められたら既存の生成元と17骨の契約を確認し、原型で稼働中のモデルを置換しない。

設定画や変更前の画像がある場合は[輪郭比較と面構成の検査](../island-review/references/guide.md)を使い、同じ姿勢で --views --clay --transparent を指定する。衣装の動作検査は --source と --frames で複数時点を調べる。
