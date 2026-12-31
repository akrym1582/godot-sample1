# 旅人の単一 Humanoid リグ候補

現状は **Godot標準56枠＋補助35骨、人体の骨格は一つで91骨**。#36 の比較のような旧人体80骨＋表示81骨の常駐は不要。袖・袴の従来の変形格子はそれぞれ専用の骨格を使う。既存の通常起動は元の80骨・8 Actionのまま。

- 新規 Root は腰から独立した無ウェイトの移動親。Chest、UpperChest、Neck、左右Shoulder、左右Toes、左右Eye に局所ウェイトを再配分。両LODで元の顔の表面頂点と色、髪、衣装、Blinkモーフを保持。
- 既存の目の部品とまぶたは同一描画バッチにある。公式エクスポーターの部品範囲を原本GLBのSHA-256と照合し、目の中心側だけを左右のEyeに配分した。まぶた・縁・閉じるモーフは保持。試験範囲は小さな視線移動6°で、球状眼球としての全方向・全表情は未確認。
- **Jaw** は Head 直下の顎関節。元の唇の合わせ目で顔と唇の線を分割し、下唇と顎先にウェイトを配分。口角から頬・顎下へなだらかに弱める。元の平らな口内3部品を奥行きのある口腔・上歯列・舌に置換した。小〜中程度の開口向けで、舌や個々の歯を独立操作する機構は持たない。
- Godotの公式プロファイルから親子と軸を取得。腕や脚の縦軸は旅人の実際の関節線へ合わせ、各骨の長さ・関節中心・外観を保つ。標準名・階層とアニメーションのレスト変換を実証した候補で、形を維持するため外観上のバインド姿勢はTポーズへ作り替えていない。
- 旧IK・Action・布が従来の座標を読む箇所は pose_space.gd に集約。旧座標を同じ Skeleton3D のレスト座標へ変換する。追加の身体骨に割り当てた袖ウェイトは布の従来の格子番号を変えず末尾に割り当てる。
- つま先と肩は原本でも左右のポーズや形状が同一ではない。単独10°での変位、配分量を両LOD・左右の別集計で比較。つま先は右の影響が大きいため、靴の折れ線と接地中の曲げを追加調整する場合は両LODで揃える。

## 生成と検証

Godot 4.8、Python（NumPy・SciPy）、Blender 4.3.2。リポジトリ直下で実行。入力のアニメーションは [#35の取込手順](../motion/README.md) と [#36の採用データ一覧](../humanoid_study/sources.json) に従って生成する。ACCAD Female 1の歩行・走行・左旋回・しゃがみには、[前腕基準の手首補正](../humanoid_study/README.md#手首の違和感を抑える別-action)を各クリップに適用する。KayKitの短いジャンプは元の取り込み結果を使う。素材の生データと変換済みバイナリは含めない。

```sh
godot --headless --import
godot --headless --script tools/single_humanoid/profile_dump.gd | tail -n +3 >/tmp/profile.json
python3 tools/single_humanoid/build.py --profile /tmp/profile.json --out /tmp/single-traveler \
  --clip /local/ACCADWalkWrist.glb

godot --headless --script tools/single_humanoid/verify.gd -- /tmp/single-traveler
python3 tools/single_humanoid/editor_probe.py /tmp/single-traveler/ACCADWalkWrist.glb \
  --out /tmp/single-editor

godot --headless --fixed-fps 60 --script tools/single_humanoid/gameplay.gd -- \
  --wafuku --rig-dir=/tmp/single-traveler
godot --headless --script tools/single_humanoid/reel.gd -- \
  --wafuku --rig-dir=/tmp/single-traveler --clip=/local/ACCADWalkWrist.glb

blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P tools/single_humanoid/editable.py -- /tmp/single-traveler/Traveler.glb /tmp/Traveler-single-near.blend
```

- gameplay.gd は通常の main.tscn を起動し、開発時にだけモデルを候補へ差し替える。従来の入力イベントで走行・二段ジャンプ・反転・着地を通す。Android向けの既存プリセットと通常アプリには組み込まない。
- reel.gd は旧8 Actionと外部クリップの対応ポーズを比較する。表示ありでは左に旧リグ、右に単一候補、近・遠LODの順。Godot引数に --write-movie /tmp/compare.avi --fixed-fps 24 を加えて収録できる。--joints で追加関節の単独プローブを続ける。外部クリップは位相を固定した試写で、ゲームの入力応答や足IKと統合した動作ではない。
- 手首の比較では `--no-baseline --before-wrist-dir=/local/uncalibrated --clip=/local/ACCADTurnWrist.glb` を使う。補正前の `ACCADTurn.glb` を指定ディレクトリに置く。左旋回で前腕に対する手首の最大曲げが左96.2°・右87.5°、しゃがみで左93.0°・右85.2°だった。補正した試写ではすべて25°以内。握りや手が床につく動作への一律適用は避ける。
- editor_probe.py は別プロジェクトで実際のGodotインポーターとBoneMapを使用し、標準名のAnimationLibraryを確認する。既存のレストに再ベイク済みなのでRest Fixerによる上書きは無効。静止の補助トラックは実ゲームの握りや顔を上書きしないよう、採用時に分離する。
- benchmark.gd は同じアクター移動列を固定60Hzで評価する。--rig-dirを省略した場合と指定した場合を別プロセスで走らせ、アニメ更新と布計算のCPU時間のp95と、起動後からアクター追加時までの静的割り当て差を比較する。これは描画時間、実機メモリ、確定した高速化を表す値ではない。
- #35取込コピーへの対策を別コミットにした。GLBもglTFと同様に相対ローカルURIだけを読み、外部バッファをSHA-256で追跡。保存した.Blendには旅人のスキンと骨格だけを残す。check_import_safety.pyで相対パス許容・外部URI拒否・保存物を確認できる。

## 顎の比較

`scripts/traveler_glb.py --contact-map` の部品範囲をSHA-256固定の原本に適用する。開閉角は旅人の口の傾きに合わせた軸を基準にした。Godotの見本は衣装付きで両LODの正面と斜めを撮る。比較元に #37 の生成済みGLBを渡す場合は `--reference` を追加する。

```sh
godot --resolution 1080x720 --script tools/single_humanoid/portrait.gd -- \
  --wafuku --rig-dir=/tmp/single-traveler --stills=/tmp/portrait
godot --fixed-fps 24 --write-movie /tmp/jaw.avi --script tools/single_humanoid/portrait.gd -- \
  --wafuku --rig-dir=/tmp/single-traveler
```

- 静止画は0°、3°、7°、0°の順。動画像は0〜7°の開閉とBlinkを重ねる。編集用Blenderは1〜73フレームにJaw単独のActionを持つ。15フレームが3°、49フレームが7°、73フレームで閉口。元の8 Actionは別ファイルで保持。
- 近距離のSkinは29,464頂点から30,196頂点へ。旧口内618頂点を置き換え、元からある2,311頂点のウェイトを変更。遠距離は3,259から3,774頂点へ、旧口内112頂点を置き換え、308頂点のウェイトを変更した。元の顔の外側の座標・色・法線を両方で照合する。
- 7°を超える開口、口形別の発話、頭部を極端に傾けた場合の口内は未評価。遠距離メッシュを拡大すると口角や顎の輪郭に簡略化が見える。

## 受け入れ範囲

PC上で両LODの実ジオメトリ、Bindの単位変換、追加骨単独の有効変位、旧8 Actionおよび外部モーションのレスト変換を検査。外部クリップの足接地と袖の接触には個別の検証が必要。残る判断は顎と視線の広い範囲、左右つま先の配分、女性実測モーションのゲーム入力・床接地への統合、Android上で候補を有効にした実機測定。既知の短いHOME復帰のテストは変更していない。

[Godot 標準プロファイル](https://docs.godotengine.org/en/stable/classes/class_skeletonprofilehumanoid.html) · [Godot 3D スケルトンのリターゲット](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html)
