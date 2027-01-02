---
name: island-wafuku
description: Blenderで着物、浴衣、羽織、行灯袴・馬乗袴、帯、衿、袖を設計し、着付けと動作時の布の変形を確認する時に使う。
---

# 和服の構造

1. **最初に正面・側面・背面の三面図を確認する。** [共通の制作手順](../island-review/references/character.md)に従い、揃っていれば再利用する。不足時は新規なら設定画やラフ、既存なら修正前のモデルから作成する。衣装は腕を開いて袖付けと背面を、腕を下ろしてたもとの落ち方を確認する。
2. [部位別の手順](references/guide.md)を読む。以下は新規の静止原型を作る例。既存モデルには[撮影手順](../island-review/references/guide.md)の `--source` を使い、原本を維持する。

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/study-wafuku-01 --outfit haori --sleeve 0.26 --pair Andon,Kimono --pair Haori,Obi --pair Kimono,BaseLayer --three-views
```

3. `three_views.png` を開く。衿から腰までの重なり、袖付けと開口、帯と袴の断面を確認する。着座、蹴り、跳躍の下降と接地後で、裾・袖・髪がどう遅れて戻るかを見る。
4. 同じ角度で修正前後を比較し、実測と目視結果、静止原型では未検証の動きを区別する。[原型の実装](scripts/wafuku.py)の既定値はキャラクターごとに見直す。

## ベイクと実時間の布を併用するとき

物理格子の点ID・トポロジー、単位、座標系、動作フェーズを固定し、Blenderの記録を同じ近遠の表示転写に通す。元の型紙の布長と着装時の空間位置を別に扱う。完全再生は撮影された条件での比較に使う。実時間では縫い目と腕・袴・地形との接触を先に満たし、目標姿勢を使う場合は布の自由部分に弱く作用させ、未対応の動き・風・接触時には弱める。比較は無風と突風、速度切替、着地回復を同じ実メッシュで確認する。型紙やピンが衝突形状と競合したら、衝突を外した試験は原因の切り分けに限る。再現コマンドと実測例は[布の併用試験](../../../docs/cloth-hybrid-study.md)を参照。
