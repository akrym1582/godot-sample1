# Traveler モーション取込

FBX、GLB/glTF、BVH を Blender 4.3.2 でオフライン変換し、旅人の既存の骨名・レスト姿勢で編集できる Action を作る。ゲーム標準の8本とアバター資産への組み込みは別工程。変換前に入力ファイルの配布条件を確認する。

## 再現手順

以下はリポジトリ直下から実行。Blender の自動スクリプト実行を無効にし、入力は手元に置く。プロファイルと切り出し条件はレシピとして保存できる。ビルド先には新規ディレクトリを指定する。

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P tools/motion/retarget.py -- /path/to/Knight.glb --inspect

blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P tools/motion/retarget.py -- /path/to/Knight.glb \
  --profile kaykit-adventurers-v1 --action Jump_Full_Short_Rig \
  --name JumpStudy --fps 60 --out build/motion/jump-study

godot --headless --import
godot --script tools/motion/preview.gd -- --wafuku --baseline \
  --clip="$PWD/build/motion/jump-study/JumpStudy.glb"
```

- `--clip` は複数指定可。左右キーでクリップ選択、Space で一時停止、L で近・遠 LOD、C で視点変更、R で再開。既存 Walk も一緒に見るには `--baseline`。座り動作の比較に椅子は置いていない。プレビューは同じ旅人と布のソルバーを使う。床への接地 IK やゲーム内の速度・ジャンプ連動は実行しない。
- `--headless` を付けると GLB と JSON の組、80骨のレスト・階層、対象チャンネルを検証してサンプルを評価する。`--save-library=user://WalkStudy.tres` は同じボーン用の `AnimationLibrary` を保存する。トラックは `Skeleton3D:Pelvis` 等。JSON のフェード・接地候補・ライセンス情報は各 Animation の `motion_import` メタデータにも入る。既存サンプラーと同じ回転・腰位置のサンプル形式。ゲームのサンプラーに新規 Action を登録する設計・調整は別途必要。
- 実画面の通し比較は `--write-movie /tmp/motion.avi --fixed-fps 30` を Godot の引数に、`--capture` をユーザー引数に追加する。各クリップを近・遠の順に表示し終了する。
- 出力は編集可能な `.blend`、メッシュを含まない `.glb`、計測・設定・ハッシュの `.json`。通常の実行画面には外部ファイルの読込機能を追加していない。

## 共通ボーンとプロファイル

`islandlife.humanoid/1` は Godot の `SkeletonProfileHumanoid` の意味名を使う。例えば `Hips → Pelvis`、`LeftUpperArm → ArmL`、`LeftLowerLeg → KneeL`。旅人の変換先は `profiles/traveler.json` が固定する。Godot 側では同じ表を実際の `BoneMap` に設定し、意味名を検証する。Godot の自動ボーン改名や Rest Fixer はこの変換と併用しない。書き出した GLB は旅人のレストをすでに持つ。

15本の体幹・頭・四肢を必須とする。指は `--fingers` で完全な鎖を持つ指だけを対象にできる。Root は抽出用。旅人に独立した胸・首・鎖骨・つま先を追加せず、入力側の未対応の親関節の動きは子のグローバル回転に含める。顔、髪、布、鞘、装備に出力チャンネルを作らない。

- `--profile common` は意味名と一般的な別名を照合する。名前空間の接頭辞や区切り文字を正規化する。別名の候補が複数ある場合、欠けている必須骨、重複、左右や最近接の対応親が一致しない場合は停止する。入力に複数の Armature がある時は正確な `--armature` を選ぶ。
- 未対応のモデルには版付きプロファイルを複製し、`bones` にソースの正確な名前を指定する。一意の名前は文字列、別名は配列。余分な親・捻り骨は対応表に加える必要がない。単一の `Spine` には上腕と頭の共通の祖先をマップする。既定の入力 up は Blender の +Z。前方向は `--forward=-Y` 等で確認し、BVH の入力軸は別途 `--bvh-forward=-Z --bvh-up=Y` で指定する。
- `--alignment rest` はレストからの回転差を移す。`direction` は腕と脚のセグメント方向を揃えてから移すので、Tポーズから腕を下ろしたレストへの変換に使える。固有の肘・手首の向きはプロファイルの `rotation_offset_degrees`（意味名→局所 XYZ 度）で調整する。非一様スケール・反射・せん断の Armature は拒否する。
- 回転は正規化し、隣り合うキーを同じ半球に揃える。位置は腰のみ。骨間の距離は旅人の値を保ち、腰の移動量は脚長比で換算する。単位が分かっている場合は `--scale` で上書きでき、`--height-offset` は腰に加える明示的な高さ補正（m）。
- `--crop FIRST LAST` は Blender が読んだ元 Action の実数フレーム番号。出力 `--fps` に端数を丸めて両端をサンプルする。`--loop` はループ指定で、端のポーズや速度を自動補修する機能ではない。`--blend` は入出それぞれの推奨秒数。
- `--planar detrend`（既定）は腰の始点と終点を結ぶ水平移動を差し引き、途中の揺れを残す。`lock` は水平腰移動を全除去する。高さは維持する。独立 Root がある場合は既定でそのヨーの始点からの変化を除く。`--root-yaw keep` では保持する。腰だけで回る素材の回転は腰に残る。`--trajectory` は除去した平面移動・ヨーを時刻付きで記録する。ゲーム物理には適用しない。

## 評価と素材管理

```sh
godot --headless --import
python3 tools/motion/test_retarget.py
```

合成 BVH で別名・異なる関節軸/骨長・移動と回転するルート・Godot 再読込を確認。左右逆、必須骨欠損、曖昧な名前の拒否も検査する。既定の `scripts/check.sh` に Blender 依存は追加していない。

評価済みの外部ファイルは [sources.json](sources.json) に入手元・作者・固定リビジョン・入力 SHA-256・CC0 条件・変換内容を記録した。歩行は KinemIQ v1.0 FBX ZIP の `FBX/Walk_forwards.fbx` を抽出して `--profile kinemiq-v1 --name UALWalk --loop`。KayKit は記載リビジョンの Knight GLB から `Jump_Full_Short_Rig`、`Running_A_Rig`、`Sit_Chair_Down_Rig`、`Cheer_Rig` を個別変換。生素材、生成バイナリ、素材側のメッシュはリポジトリに追加しない。既知ハッシュの確認済みクリップはプレビューでも作者と CC0 を表示する。新しい素材を採用する際は元ファイルの条件と改変箇所を記録し、必要な帰属表示を配布先に含める。

接地候補は足首の最低値から45 mm以内で、上下速度が0.35 m/s未満のフレーム。ソールの接地、つま先の向き、水平の滑り止めを保証しない。腰の高さ範囲、水平ループ差、足の端点差、回転の端点差、骨間距離誤差も JSON に記録。布のプレビューは袖格子の自由側から前腕線分への最短距離を出す。これは骨軸までの距離で、衣服の貫通深さ・表面距離とは異なる。原本の体型や T/A ポーズ、骨の数、衣装の制約によっては足の浮き、滑り、膝や袖の干渉が残る。候補採用には実画面とモーション調整が必要。

公式資料

- [Godot 3D スケルトンのリターゲット](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html)
- [Godot 3D インポート設定](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/import_configuration.html)
- [Godot SkeletonProfileHumanoid](https://docs.godotengine.org/en/stable/classes/class_skeletonprofilehumanoid.html)
- [Blender BVH インポート](https://docs.blender.org/manual/en/4.3/addons/import_export/anim_bvh.html)

### 試料の結果

Blender 4.3.2、Godot 4.8 の固定60 Hzの試写。距離は m。手作り Walk は同じ試写での参考値。

| Action | 最低足首 | 最低腰 | 腰の水平ループ端差 | 主な調整点 |
|---|---:|---:|---:|---|
| 既存 Walk | 0.069 | 0.969 | — | 基準 |
| Quaternius Walk | 0.171 | 1.026 | <0.000001 | 足の浮き。右足首のループ端差は約22 mm |
| KayKit Running A | 0.099 | 0.849 | 0 | 走行速度と足の位相合わせが必要 |
| KayKit Short Jump | 0.100 | 0.625 | 0 | ゲームのジャンプ時間や足の接地に合わせる |
| KayKit Chair Down | 0.101 | 0.932 | <0.000001 | 椅子との位置合わせが必要。ワンショット |
| KayKit Cheer | 0.101 | 0.856 | 0 | 上腕・袖・手の接触を別角度でも確認する |

上記変換で骨間距離の最大誤差は 0.000001 m 未満。前腕線分から袖格子の候補点までの最小距離は、試写の近・遠LODで約 92〜125 mm の範囲。これは皮膚や布表面の衝突測定ではない。走行は再読込・数値評価、ほか4クリップは近・遠LODの映像でも比較した。BVH の回転は合成素材で検証した。市販の人間モーションや実機は未検証。
