# 再現と比較

初めに[対象の三面図を確認する](character.md)。4 つの island-* を隣に置き、リポジトリ直下で実行する。Blender 4.3.2、同梱 Python・NumPy・glTF 入出力を使用。各部のスクリプトは共通の [study.py](../scripts/study.py) から呼ぶ。空でない出力先は上書きしない。

## 三面図の撮影

必要な場合に次のどちらかを選ぶ。新規は静止原型を作る。既存は `--source` に対象の .blend・GLB・glTF、`--frame` に正面向きの基準ポーズの番号を渡す。以下の 2 行目は、旅人を含む版での実行例。

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/look01 --outfit haori --three-views --clay --transparent
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --source art/Traveler.blend --frame 1081 --out build/pose01 --three-views --clay
```

- `--three-views` は CPU Cycles で `front.png`、`side.png`、`back.png` を同じ姿勢、同じ正投影倍率で撮り、この順で `three_views.png` に並べる。各方向 512 × 512。側面を単独で拡大しない。図を開き、顔の向き、頭頂と足底、袖と指先が収まっているか確認する。
- `--views` は上の三面図を先に作り、続いて全身の斜めと、Head または `--focus` で指定したメッシュの正面・斜め・側面の近景を撮る。2 つの撮影オプションはどちらか一方を使う。どちらも省けば画像は作らない。
- Z が上、既定の正面は −Y 側。別の向きなら `--front-axis=+Y`、`--front-axis=+X`、`--front-axis=-X` を選ぶ。向きは GLB の読み込み後に Blender 内で確認する。カメラだけが回り、寸法の XYZ はワールド座標のまま。頭部の正中線の自動計測は −Y 向きに限る。
- カメラは各フレームの表示範囲から合わせ直す。別の版や別ポーズを比較するときは、`report.json` の寸法で縮尺と床位置を確認する。ジャンプの実際の高さを見る場合は固定カメラを併用する。
- 原本からは現フレームでビューポートとレンダーの両方に表示されるメッシュの評価形状を取り、別シーンで撮影する。原本のカメラ、ライト、背景、コンポジットは使わない。表示中の床や周囲のモデルも入るので必要なら作業用コピーで隠す。未実体化のインスタンス、曲線の髪、スクリプト必須のリグは別途確認する。

## 出力と再読込

新規は `study.blend`、`study.glb`、`report.json` を作る。既存の `--source` は検査のみで書き戻さない。初回に作った原型と書き出し後を比較する場合は、別フォルダーに出す。

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --source build/look01/study.glb --out build/round01 --views --focus Head --pair Andon,Kimono
```

## IslandLife の既存アバター
ゲーム側の確認を依頼された場合のみ、READMEの開発環境でインポート後に行う。既存の build/Traveler.glb が必要なら別名へ退避してから再出力する。
```sh
mkdir -p build
godot --headless --script tests/model_export.gd
blender -b --factory-startup --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --source build/Traveler.glb --out build/traveler01 --min-bones 17 --views
```
bones の該当リグが正確に17本か確認。--min-bones は最大骨数の下限だけを検査する。actions の名前と実際に再生中のクリップは別。--frame 12 は読み込み時に有効なトラックだけを評価する。ポーズが変化したか画像で確認。ゲームの瞬きや髪の光沢は tests/character_views.gd の実行画面で比較。scripts/sculpt.py は手、scripts/tailor.py は上衣の再生成用で既存ファイルを書き換えるため、検査だけなら実行しない。

## 数値と目視の使い分け
- meshes のキーをそのまま --focus または --pair 名前1,名前2 に渡す。空白を含む時は引用符で囲む。複数組は --pair を繰り返す。評価済みワールド座標で面同士の交差候補を数え、先頭12組の面番号を保存。番号はモディファイア適用後のもの。完全な内包、布の表裏、自己交差、面間の余裕、他フレームは判定しない。
- triangles は検査対象の表示メッシュの三角形換算合計。tiny_faces はローカル面積が 1e-12 未満の面数。重なった別物体や未接続の境界は含まない。bounds の上下端、寸法、左右対称性と併読する。布の接合部は交差しても見えない場合がある。
- 結果には「条件と視点／観察した差／変更した値／再検査の結果／残る制約」を残す。4サンプルの確認画像はノイズを含む。顔の好みや布の時代考証は数値だけで合格にしない。

## 動作確認
`python .agents/skills/island-review/scripts/smoke.py` で一時ディレクトリに4種を作り、主要部品、指定ペア、.blend と GLB の再読込、原本のハッシュ、三面図の寸法、フレーム別出力、範囲外入力を検査する。BlenderがPATHにない場合は第一引数に実行ファイルを指定。
[Blender コマンドライン](https://docs.blender.org/manual/en/4.3/advanced/command_line/arguments.html)・[BVHTree](https://docs.blender.org/api/4.3/mathutils.bvhtree.html)・[Godot 3Dシーン取込](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/index.html)

## 設定画・前回版と重ねる
正投影、同じ姿勢、同じ衣装で比較する。先に輪郭と大きな陰影を見て、最後に色と小物を戻す。--clay は単色、--transparent は背景透過。どちらも --three-views または --views と併用し、保存済みのモデルには適用されない。新規試作での例を示す。

```sh
blender -b --factory-startup --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --out build/form01 --views --clay --transparent
python .agents/skills/island-review/scripts/compose_review.py --ref reference/front.png --render build/form01/front.png --out build/form01/compare.png --measure --gameplay-px 128
```

比較だけ外部Pythonの Pillow が必要。ref は手元の設定画に差し替える。背景透明が望ましく、不透明の場合は四隅の平均色との差で切り抜くので背景が複雑なら使わない。render 側は透過必須。PNG と同名の JSON が出る。IoU は外接枠の高さと中心を揃えた輪郭の共通面積÷和集合。band_width_diff は頭から足まで10区間の中央で測る全高比幅の差（出力−基準）。例として +0.03 はその位置が身長の3%分広い。袖が手や腰を隠せば胴の幅は測れない。実寸は bounds で別に検証。128px は仮の表示高。目、指、髪の房、帯の色境界がゲーム画面で読めるか確認する。IoU に一律の合格点は設けない。

## 面構成とフレーム別の検査
topology の islands は辺でつながる頂点群、open_edges は片側だけに面のある辺、wire_edges は面のない辺、crowded_edges は3面以上が共有する辺、flipped_neighbors は隣接面の向きが不整合な辺、high_valence は6本以上の辺が集まる頂点の数。評価済み形状での集計。服の開口や別パーツの目には意図した境界がある。GLBではUVや法線の分割と三角化が入るので編集前の四角面率を推測しない。

```sh
blender -b --factory-startup --python-exit-code 1 -P .agents/skills/island-review/scripts/study.py -- --source build/Traveler.glb --out build/poses01 --frames 1 6 12 --min-bones 17
```

各 frame_XXXX/report.json から正確なメッシュ名を取り、別出力先で --pair と --views を加える。区間は有効な動作に合わせる。静止モデルや未選択のアクションで同じ形を繰り返した時は「動作未確認」とする。最大交差フレームとその前後の画像を開く。

## 参考にした実装と配布条件
- [Blender Expert Skills](https://github.com/edemaistre/blender-expert-skills/tree/2c03822b33152cebe2f8fce2dded39de4ad8265c) の造形、リトポロジー、髪、段階別の確認方法を参考にした。geometry.py と描画拡張はこのプロジェクト用の独自実装。
- [Blender Skills](https://github.com/EL4CTEO/blender-skills/tree/d26a1324ab74b5e1b952b1f7d5e776231d3aae8e/skills) の衣服、表情、アセット検査を参照。上流の実行環境は不要。
- [Blender Game Skills](https://github.com/majidmanzarpour/blender-game-skills/blob/f5a1a73aad4a75911185df76dcafd60b1a506c6d/skills/blender-image-to-3d/scripts/compose_review.py) から比較スクリプトを導入。空マスクと背景不透明な出力の検出を追加。[MIT許諾文](../scripts/compose_review.LICENSE.txt)を同梱。
