# 旅人の標準骨格スタディ

#35 の取込ツール、#34 の8 Action、ゲームの通常入口を保った別試作。外部データは ACCAD Female 1 の自然な歩行、走行、左90度旋回、しゃがみを選んだ。公式出所、各ファイルの SHA-256、切り出し区間、CC BY 3.0 帰属は [sources.json](sources.json)。

| | A　現行リグ + BoneMap | B　標準名 + 独立 Root |
|---|---|---|
| 対応 | 45 / 56 | 46 / 56 |
| 骨格 | 既存80骨 | 対応45骨を標準名に改名、無ウェイトの Root → Hips を追加した81骨 |
| レスト・スキン | 現行 | 元の変換、頂点、ウェイト、逆バインド、モーフを維持 |
| IK と布 | 既存骨で計算 | 既存80骨を制御用に維持、標準名骨格を表示に使用 |
| 費用 | 高速化や移行の負担が小さい | 骨格の二重化と同期。端末上の性能は未計測 |

対応する45枠は腰、脊柱1本、頭、上腕・前腕・手、腿・すね・足、左右30指。胸、上胸、首、両肩、両つま先、両目、顎に独立骨はない。まばたきはモーフで維持。衣装、髪、装備を人型枠へ当てない。Bも +Z を正面にした旅人固有の腕を下ろしたレスト姿勢で、Godot標準のTポーズへ組み直した骨格ではない。T/A差や異なるボーン軸の変換には引き続き #35 の取込を使う。

## 再現

先に [モーション取込ガイド](../motion/README.md) の Godot インポートを行う。入力はプロジェクト外に置き、出力は未作成のディレクトリにする。

```sh
# sources.json の公式 ZIP から1本を展開し SHA-256 を確認。
blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P tools/motion/retarget.py -- /local/Female1_B03_Walk1.bvh \
  --profile tools/humanoid_study/accad-female1-v1.json \
  --name ACCADWalkCycle --crop 93 131 --trajectory --out /tmp/accad-walk-cycle

python3 tools/humanoid_study/prepare.py --out /tmp/rig-study \
  --clip /tmp/accad-walk-cycle/ACCADWalkCycle.glb

godot --headless --script tools/humanoid_study/compare.gd -- --wafuku \
  --canonical-dir=/tmp/rig-study --maps=/tmp/rig-study \
  --clip=/tmp/accad-walk-cycle/ACCADWalkCycle.glb

godot --headless --fixed-fps 60 --script tools/humanoid_study/gameplay.gd -- \
  --wafuku --canonical=/tmp/rig-study/TravelFar.glb
```

- B の Traveler.glb・TravelFar.glb は Blender 4.3.2 で81骨を持つ編集用 .blend に保存できる。添付メッシュ無しの Actions.glb は8本の検証用。
- compare.gd は全アニメーションキーを比較。両LODで世界座標を揃え、ボーン・バインド行列、Blink、袖格子を照合する。描画ありでは左右表示、←・→で選択、LでLOD切替。--world は島のメインシーンを舞台にする。外部クリップの観察中はプレイヤー物理を止める。通常操作の回帰は gameplay.gd で既存のタッチ・走行・反転・二段ジャンプを使う。
- 動画を撮るには Godot の --write-movie /tmp/rig.avi --fixed-fps 24 と、ユーザーオプションの --capture を使う。外部動作だけは --external-only。ACCAD の歩行・走行は最初の向きを左右とも正面に合わせて観察する。クリップの軌跡自体は変更しない。
- Godot 標準インポーターは次の専用プロジェクトで検証する。既存の .import は変更しない。

```sh
godot --headless --script tools/humanoid_study/editor_import.gd -- prepare \
  /tmp/accad-walk-cycle/ACCADWalkCycle.glb /tmp/rig-study/ACCADWalkCycle.glb /tmp/import-study
godot --headless --path /tmp/import-study --import
godot --headless --path /tmp/import-study --script tools/humanoid_study/editor_import.gd -- check
```

BoneMapを編集用インポートに使うAとBで、AnimationLibraryの動き16トラックのキーが一致。AのGodot Bone Renamerは指30本の静止キーも補う。ゲームの握りを上書きしないよう、この追加トラックは統合時に除く。Rest Fixer の軸や位置のスケール補正は無効にした。

## 創作・採用の判断

ACCAD歩行の近い位相同士を切り出すと、初回の試し区間に比べて足首の始終差は左292→15 mm・右586→30 mmに縮んだ。最低足首は既存Walk 69 mm、ACCADの自動比例197 mm、明示的な cm→m 縮尺187 mm。明示的に腰を99 mm下げると98 mmまで近づいた。ソールの接地やめり込みの解消を示す数値ではない。水平腰の始終差は1 µm未満、途中の揺れは約46 mm。Runは片足端差が約116 mm残る。リグ名を変えてもこれらの結果は同じ。

選んだACCAD素材に着座は含まれない。#35 の KayKit 着座は読み込めるが、椅子との寸法合わせが別途必要。走行・旋回を実測どおり再生するだけでは入力への追随を評価できない。速度と位相、接地ロック、ターン・着地のブレンド、腕を大きく動かすときの袖を、既存の操作感と照合する。布の近似接触や前腕の骨軸までの距離は表面の非貫通を保証しない。

現段階ではAで素材を増やすのが低リスク。Bを全互換の標準Tポーズへ移す場合は、Astraの別工程で、胸・鎖骨・首の支持追加、レスト補正、袖付けと脇、握りと装備、8 Action と両LODの変形を比較する。

- [Godot Humanoid Profile](https://docs.godotengine.org/en/stable/classes/class_skeletonprofilehumanoid.html)
- [Godot 3D リターゲット](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html)
- [ACCAD Open Motion Project](https://accad.osu.edu/research/motion-lab/mocap-system-and-data)

## 手首の違和感を抑える別 Action

ACCAD の試走では、最初の計測では旅人のレストに対する手首の曲げが左88°・右77°近くまで達した。名前変更による差ではなく、入力手首の回転と旅人の腕・手の基準姿勢を合わせた結果。wrist_guard.py は #35 の編集用 .blend から別 Action を作る。前腕に対して中指側の軸がまっすぐな状態を基準に回転を分け、ねじりと曲げを別々に制限する。既定はねじり20°、曲げ25°。これは汎用の解剖学的制約ではなく、比較用のキャリブレーション。

```sh
blender -b --factory-startup --disable-autoexec /tmp/accad-run/ACCADRunCycle.blend --python-exit-code 1 \
  -P tools/humanoid_study/wrist_guard.py -- \
  --metadata /tmp/accad-run/ACCADRunCycle.json --name ACCADRunWrist \
  --out /tmp/accad-run-wrist
```

前後の角度は JSON に記録。歩行と走行で、GLB の両手首以外の値と時刻キーが同一であることを確認した。足運び、肘、袖の接触判定、既存の握り処理への影響は別に評価する。手で物を持つ・接触する動作へ制限を一括適用しない。
