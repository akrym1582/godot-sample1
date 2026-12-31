# Blenderからゲームの動きを編集する

## 原本と出力

Blender 4.3.2 と Godot 4.8 stable を使う。プロジェクトのルートで実行する。

```sh
blender -b --factory-startup --python-exit-code 1 -P scripts/travel_actions.py
godot --headless --import
bash scripts/check.sh
```

最初のコマンドは既存の TravelFar を読み、編集用の `build/IslandLife-Actions.blend` と、骨格とアニメーションだけの `avatar/Actions.glb` を生成する。実行すると両方を上書きするので、手で編集した原本は別名で保存する。CI と通常の起動にはコミット済み GLB を使う。

Blender でアーマチュアを選び、ドープシートの「アクションエディター」で下表の Action を選ぶ。再生範囲は最初は Walk の 0–40。操作中にキーを直接編集した場合の書き出しは次のとおり。

```sh
blender -b build/IslandLife-Actions.blend --python-exit-code 1 -P scripts/travel_actions.py -- --export-only
godot --headless --import
```

| Action | フレーム（60 fps） | 編集の基準 |
|---|---|---|
| Resting | 0–168 | 呼吸と小さな重心移動 |
| Walk / Run / Dash | 0–40 / 0–32 / 0–24 | 左接地からの一周期。半周期ずらして右接地。端の値と接線を揃える |
| Launch / Rise / Fall | 0–6 / 0–16 / 0–22 | 踏み切り、上昇、頂点から下降。境界で隣の姿勢と合わせる |
| Land | 0–16 | 接地から膝で吸収し、移動または待機に戻る |

名前、レスト姿勢、既存トラック（15骨の回転と Pelvis の移動）を維持する。補助骨にキーは不要。アクションの追加や骨の追加は読み込み側とテストにも反映する。生成コードを原本とし、手修正を残す場合はキー値も更新する。

## ゲーム内での反映

`avatar/actions.gd` は読み込んだ AnimationPlayer から各 Animation を取得し、物理更新で時刻とブレンド率を指定する。移動距離に同期するので Blender プレビューとは再生速度が異なる。通常歩行 2.15 m/s、ダッシュ 8 m/s。Run は加速・減速の途中にも使う。空中は現行の初速 7 m/s と重力 19 m/s² に合わせ、踏み切り時の支持脚に応じて左右を入れ替える。別のジャンプ仕様では位相の再確認が必要。

身体はゲーム側が動かす。骨盤と上体、腕にキーを適用し、遊脚中のみ足首の目標にキー姿勢を一部反映する。接地中は従来の足裏固定、地面追従、旋回補正を優先する。足首のピッチは既存の接地曲線が制御する。髪・袖・袴・鞘の処理は引き続き実行時に行う。Blender の試写だけでは IK や衣服の動きを確認できない。

## 同じ入力による比較

描画可能な環境で以下を実行する。前者が旧姿勢、後者が新姿勢。各 300 枚を `user://actions-old/` と `user://actions-new/` へ 30 枚/秒相当で記録する。両方ともゲームのシーンにスティック、ダッシュ、ジャンプのタッチを与え、比較用カメラと近遠切替のみ固定する。

```sh
godot --fixed-fps 60 --resolution 640x360 --script tests/action_views.gd -- --wafuku --eco --classic-motion
godot --fixed-fps 60 --resolution 640x360 --script tests/action_views.gd -- --wafuku --eco
```

`tests/rig.gd` は全 Action の到達、靴底の接地、斜面、切り返しを確認する。`tests/posture.gd` と `tests/axis.gd` は腕脚の逆位相と横揺れを、`tests/turn_drape.gd` は開始時刻を変えた布の追随も検査する。帯や装備を含む全三角形の無交差は保証しない。

## 比較用に調べた資料

同梱 Action は本プロジェクトで作成。外部のモーションや派生データは含まない。比較実験に限り [Open Motion Project](https://accad.osu.edu/research/motion-lab/mocap-system-and-data)（ACCAD/The Ohio State University、[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)）の歩行3周期、走行1周期を抽出し、腕、肘、脚、体幹の回転を縮尺調整して8位相に合わせ、既存の骨格で試した。元の周期とゲーム速度の差が大きく、袖の前振りと姿勢の両方を保つ点で自作案を優先した。

| 比較元 | SHA-256 |
|---|---|
| [Female1_bvh.zip](https://accad.osu.edu/sites/accad.osu.edu/files/Female1_bvh.zip) | 84543297a24fe9900449675837b5b7758c5208d0f56b699d10a3eb362a46530a |
| Female1_B03_Walk1.bvh | 10acc687217a734ed2cb06e4f8d8e842a86a0f5f6946c03db7a93f07eba5edd3 |
| Female1_C03_Run.bvh | 5d7cc9d93b44eccd6082f53a487b977d82c8fa8e3018a145d10480f3cad012c0 |
